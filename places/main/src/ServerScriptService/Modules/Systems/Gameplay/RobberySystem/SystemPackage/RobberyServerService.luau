--!strict

--[[
	Robberies. The player repeats patterns to open a till, and each one adds to the
	take. They can run with what they have at any time, and are paid once they get away.
	The patterns are checked here, and so are the time and where the player is.
]]

const Players = game:GetService("Players")

const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")
const RobberyNetwork = require("./RobberyNetwork")
const RobberyTypes = require("./RobberyTypes")

export type Place = {
	Id: string,
	Name: string,
	Position: Vector3,
	Reward: number,
	RoundCount: number,
	Seconds: number,
}
export type Stage = "Started" | "Escaped" | "Failed"
export type Config = {
	-- The place the player is at and could rob.
	FindPlace: (player: Player) -> Place?,
	-- Why this player can't rob it, or nil when they can.
	GetProblem: (player: Player, place: Place) -> string?,
	-- The saved state, or nil while there is none. Times are os.time().
	GetState: (player: Player) -> { NextRobberyAt: number }?,
	-- Starts the way out. onEnded runs once, with whether the player made it and was paid.
	StartGetaway: (
		player: Player,
		place: Place,
		take: number,
		onEnded: (isDone: boolean) -> ()
	) -> boolean,
	Notify: (player: Player, message: string) -> (),
	OnChanged: (player: Player) -> (),
}
type Run = {
	Place: Place,
	Round: number,
	Take: number,
	Pattern: { number },
	-- In os.clock().
	HiddenAt: number,
	EndsAt: number,
}

const PLAYER_COOLDOWN, PLACE_COOLDOWN = 10 * 60, 15 * 60
const CHECK_SECONDS = 0.5
-- The first pattern has one more shape than this, and each after it has one more.
const SHORTEST = 2
const WRONG_SECONDS = 5
const SHOW_SECONDS, SHOW_SECONDS_PER_SHAPE = 1, 0.5

local Module = {}

local config = nil :: Config?
local runs = {} :: { [Player]: Run? }
local escaping = {} :: { [Player]: boolean? }
local placeReadyAt = {} :: { [string]: number? }
local listeners = {} :: { (player: Player, place: Place, stage: Stage) -> () }
local limiter = RateLimiter.new(6)
local random = Random.new()

local function getConfig(): Config
	if not config then
		error("RobberyServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
end

-- For alarms and the law: runs the listener at each stage of each robbery.
function Module:ObserveStage(listener: (player: Player, place: Place, stage: Stage) -> ())
	table.insert(listeners, listener)
end

local function report(player: Player, place: Place, stage: Stage)
	for _, listener in listeners do
		listener(player, place, stage)
	end
end

-- From the start until the player has gotten away or failed.
function Module:IsRobbing(player: Player): boolean
	return runs[player] ~= nil or escaping[player] == true
end

local function showPattern(player: Player, run: Run)
	local length = SHORTEST + run.Round
	run.Pattern = {}
	for index = 1, length do
		run.Pattern[index] = random:NextInteger(1, RobberyTypes.ShapeCount)
	end
	run.HiddenAt = os.clock() + SHOW_SECONDS + SHOW_SECONDS_PER_SHAPE * length
	local clockOffset = workspace:GetServerTimeNow() - os.clock()
	local view: RobberyTypes.View = {
		Name = run.Place.Name,
		Position = run.Place.Position,
		Reward = run.Place.Reward,
		Take = run.Take,
		Round = run.Round,
		RoundCount = run.Place.RoundCount,
		Pattern = run.Pattern,
		HiddenAt = run.HiddenAt + clockOffset,
		EndsAt = run.EndsAt + clockOffset,
	}
	RobberyNetwork.Changed:FireClient(player, view)
end

local function close(player: Player)
	runs[player] = nil
	RobberyNetwork.Changed:FireClient(player, nil)
end

local function fail(player: Player, run: Run, message: string)
	close(player)
	getConfig().Notify(player, message)
	report(player, run.Place, "Failed")
end

local function leave(player: Player, run: Run)
	if run.Take == 0 then
		fail(player, run, "🎭 You left with nothing.")
		return
	end
	close(player)
	escaping[player] = true
	local hasStarted = getConfig().StartGetaway(player, run.Place, run.Take, function(isDone)
		escaping[player] = nil
		report(player, run.Place, if isDone then "Escaped" else "Failed")
	end)
	if not hasStarted then
		escaping[player] = nil
		fail(player, run, "🎭 There was no way out with the loot.")
	end
end

local function getMinutes(untilTime: number): string
	local minutes = math.ceil((untilTime - os.time()) / 60)
	return if minutes == 1 then "1 minute" else `{minutes} minutes`
end

-- Starts a robbery where the player is. Returns why not when it can't.
function Module:Begin(player: Player): string?
	local settings = getConfig()
	local place, state = settings.FindPlace(player), settings.GetState(player)
	if not place or not state or Module:IsRobbing(player) then
		return nil
	end
	local placeReady = placeReadyAt[place.Id] or 0
	if os.time() < state.NextRobberyAt then
		return `🎭 Lie low for {getMinutes(state.NextRobberyAt)} before your next robbery.`
	elseif os.time() < placeReady then
		return `🎭 {place.Name} was just robbed. Its till is empty for {getMinutes(placeReady)}.`
	end
	local problem = settings.GetProblem(player, place)
	if problem then
		return problem
	end
	-- Trying counts, so failing on purpose or leaving the game doesn't give another go.
	state.NextRobberyAt = os.time() + PLAYER_COOLDOWN
	placeReadyAt[place.Id] = os.time() + PLACE_COOLDOWN
	settings.OnChanged(player)
	local run: Run = {
		Place = place,
		Round = 1,
		Take = 0,
		Pattern = {},
		HiddenAt = 0,
		EndsAt = os.clock() + place.Seconds,
	}
	runs[player] = run
	showPattern(player, run)
	report(player, place, "Started")
	return nil
end

-- Runs with what has been taken so far.
function Module:Stop(player: Player)
	local run = runs[player]
	if run then
		leave(player, run)
	end
end

function Module:Answer(player: Player, answer: unknown)
	local run = runs[player]
	-- Nobody can have repeated it while it was still being shown.
	if not run or typeof(answer) ~= "table" or os.clock() < run.HiddenAt then
		return
	end
	for index, shape in run.Pattern do
		if (answer :: { unknown })[index] ~= shape then
			run.EndsAt -= WRONG_SECONDS
			getConfig().Notify(player, `🎭 Wrong pattern. That cost {WRONG_SECONDS} seconds.`)
			showPattern(player, run)
			return
		end
	end
	local place = run.Place
	run.Take = math.floor(place.Reward * run.Round / place.RoundCount)
	if run.Round == place.RoundCount then
		leave(player, run)
		return
	end
	run.Round += 1
	showPattern(player, run)
end

local function check(player: Player, run: Run)
	if not Reach.isNear(player, run.Place.Position, RobberyTypes.Distance) then
		fail(player, run, "🎭 You left the till, and the loot with it.")
	elseif os.clock() > run.EndsAt then
		fail(player, run, "🎭 Out of time. The till locked itself with the loot inside.")
	end
end

function Module:HandleRequest(player: Player, action: unknown, answer: unknown)
	if not limiter:Allow(player) then
		return
	end
	if action == "Start" then
		local problem = Module:Begin(player)
		if problem then
			getConfig().Notify(player, problem)
		end
	elseif action == "Stop" then
		Module:Stop(player)
	elseif action == "Answer" then
		Module:Answer(player, answer)
	end
end

function Module:Start()
	RobberyNetwork.Request.OnServerEvent:Connect(function(player, action, answer)
		Module:HandleRequest(player, action, answer)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local run = runs[player]
		if run then
			runs[player] = nil
			report(player, run.Place, "Failed")
		end
	end)
	task.spawn(function()
		while true do
			task.wait(CHECK_SECONDS)
			for player, run in table.clone(runs) do
				check(player, run :: Run)
			end
		end
	end)
end

return Module

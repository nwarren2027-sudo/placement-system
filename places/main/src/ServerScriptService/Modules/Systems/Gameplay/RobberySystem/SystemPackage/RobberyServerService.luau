--!strict

--[[
	Robberies. The player repeats patterns to open a till, and each one adds to the
	take. They can run with what they have at any time, and are paid once they get away.
	Some places need a crew, who take turns with the shapes and each get the full take.
	Every press is checked here, and so are the time and where each player is.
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
	-- For each player.
	Reward: number,
	RoundCount: number,
	-- Shapes in the first pattern. Each one after it has one more.
	FirstLength: number,
	Seconds: number,
	MinCrew: number,
	MaxCrew: number,
}
export type Stage = "Started" | "Escaped" | "Failed"
export type Config = {
	-- The place the player is at and could rob alone.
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
	-- The first one leads.
	Crew: { Player },
	-- 0 while the crew gathers.
	Round: number,
	Take: number,
	Pattern: { number },
	Typed: number,
	-- In os.clock().
	HiddenAt: number,
	EndsAt: number,
}

const PLAYER_COOLDOWN, PLACE_COOLDOWN = 10 * 60, 15 * 60
const CHECK_SECONDS = 0.5
const WRONG_SECONDS = 5
const SHOW_SECONDS, SHOW_SECONDS_PER_SHAPE = 1, 0.5

local Module = {}

local config = nil :: Config?
local runs = {} :: { [Player]: Run? }
local escaping = {} :: { [Player]: boolean? }
local placeReadyAt = {} :: { [string]: number? }
local listeners = {} :: { (players: { Player }, place: Place, stage: Stage) -> () }
local limiter = RateLimiter.new(12)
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

--[[
	For alarms and the law: runs the listener when a robbery starts, with its whole crew,
	and when players get away or fail.
]]
function Module:ObserveStage(listener: (players: { Player }, place: Place, stage: Stage) -> ())
	table.insert(listeners, listener)
end

local function report(players: { Player }, place: Place, stage: Stage)
	for _, listener in listeners do
		listener(players, place, stage)
	end
end

-- From the start until the player has gotten away or failed.
function Module:IsRobbing(player: Player): boolean
	local run = runs[player]
	return (run ~= nil and run.Round > 0) or escaping[player] == true
end

-- skipped already has this on their screen.
local function send(run: Run, skipped: Player?)
	local place = run.Place
	local clockOffset = workspace:GetServerTimeNow() - os.clock()
	local crew = {}
	for index, member in run.Crew do
		crew[index] = { Name = member.DisplayName, UserId = member.UserId }
	end
	local view: RobberyTypes.View = {
		Name = place.Name,
		Position = place.Position,
		Reward = place.Reward,
		Crew = crew,
		MinCrew = place.MinCrew,
		MaxCrew = place.MaxCrew,
		Take = run.Take,
		Round = run.Round,
		RoundCount = place.RoundCount,
		Pattern = run.Pattern,
		Typed = run.Typed,
		HiddenAt = run.HiddenAt + clockOffset,
		EndsAt = run.EndsAt + clockOffset,
	}
	for _, member in run.Crew do
		if member ~= skipped then
			RobberyNetwork.Changed:FireClient(member, view)
		end
	end
end

local function notify(players: { Player }, message: string)
	for _, player in players do
		getConfig().Notify(player, message)
	end
end

local function showPattern(run: Run)
	local length = run.Place.FirstLength + run.Round - 1
	run.Pattern, run.Typed = {}, 0
	for index = 1, length do
		run.Pattern[index] = random:NextInteger(1, RobberyTypes.ShapeCount)
	end
	run.HiddenAt = os.clock() + SHOW_SECONDS + SHOW_SECONDS_PER_SHAPE * length
	send(run)
end

-- Takes everyone out of the run, and returns who they were.
local function close(run: Run): { Player }
	local crew = run.Crew
	run.Crew = {}
	for _, member in crew do
		runs[member] = nil
		RobberyNetwork.Changed:FireClient(member, nil)
	end
	return crew
end

local function fail(run: Run, message: string)
	local crew = close(run)
	notify(crew, message)
	report(crew, run.Place, "Failed")
end

-- Everyone runs with the take.
local function escape(run: Run)
	local place = run.Place
	local crew = close(run)
	for _, member in crew do
		escaping[member] = true
		local hasStarted = getConfig().StartGetaway(member, place, run.Take, function(isDone)
			escaping[member] = nil
			report({ member }, place, if isDone then "Escaped" else "Failed")
		end)
		if not hasStarted then
			escaping[member] = nil
			notify({ member }, "🎭 There was no way out with the loot.")
			report({ member }, place, "Failed")
		end
	end
end

-- One player is out, with nothing. The others go on while there are enough of them.
local function drop(player: Player, run: Run, message: string)
	local index = table.find(run.Crew, player)
	if index then
		table.remove(run.Crew, index)
	end
	runs[player] = nil
	RobberyNetwork.Changed:FireClient(player, nil)
	if run.Round == 0 then
		send(run)
		return
	end
	notify({ player }, message)
	report({ player }, run.Place, "Failed")
	if #run.Crew == 0 then
		return
	elseif #run.Crew >= run.Place.MinCrew then
		notify(run.Crew, `🎭 {player.DisplayName} is out. Here is a new pattern.`)
		showPattern(run)
	elseif run.Take > 0 then
		notify(run.Crew, `🎭 {player.DisplayName} is out. Run with what you have!`)
		escape(run)
	else
		fail(run, `🎭 {player.DisplayName} is out, and there are too few of you left.`)
	end
end

local function getMinutes(untilTime: number): string
	local minutes = math.ceil((untilTime - os.time()) / 60)
	return if minutes == 1 then "1 minute" else `{minutes} minutes`
end

local function getProblem(player: Player, place: Place): string?
	local state = getConfig().GetState(player)
	local placeReady = placeReadyAt[place.Id] or 0
	if not state then
		return "🎭 Your save is still loading."
	elseif os.time() < state.NextRobberyAt then
		return `🎭 Lie low for {getMinutes(state.NextRobberyAt)} before your next robbery.`
	elseif os.time() < placeReady then
		return `🎭 {place.Name} was just robbed. It has nothing left for {getMinutes(placeReady)}.`
	end
	return getConfig().GetProblem(player, place)
end

local function launch(run: Run): string?
	local place = run.Place
	if #run.Crew < place.MinCrew then
		return `🎭 This takes at least {place.MinCrew} of you.`
	end
	for _, member in run.Crew do
		local problem = getProblem(member, place)
		if problem and #run.Crew > 1 then
			notify({ member }, problem)
			return `🎭 {member.DisplayName} isn't ready yet.`
		elseif problem then
			return problem
		end
	end
	-- Trying counts, so failing on purpose or leaving the game doesn't give another go.
	placeReadyAt[place.Id] = os.time() + PLACE_COOLDOWN
	for _, member in run.Crew do
		local state = getConfig().GetState(member)
		if state then
			state.NextRobberyAt = os.time() + PLAYER_COOLDOWN
		end
		runs[member] = run
		getConfig().OnChanged(member)
	end
	run.Round = 1
	run.EndsAt = os.clock() + place.Seconds
	showPattern(run)
	report(table.clone(run.Crew), place, "Started")
	return nil
end

local function createRun(player: Player, place: Place): Run
	return {
		Place = place,
		Crew = { player },
		Round = 0,
		Take = 0,
		Pattern = {},
		Typed = 0,
		HiddenAt = 0,
		EndsAt = 0,
	}
end

--[[
	Joins the crew that is gathering at the place, or starts one. Returns why not when the
	player can't.
]]
function Module:Join(player: Player, place: Place): string?
	local current = runs[player]
	if current then
		send(current)
		return nil
	elseif escaping[player] then
		return "🎭 Hide the loot you have first."
	end
	local problem = getProblem(player, place)
	if problem then
		return problem
	end
	for _, run in runs :: { [Player]: Run } do
		if run.Place.Id == place.Id and run.Round == 0 then
			if #run.Crew >= place.MaxCrew then
				return "🎭 That crew is full."
			end
			table.insert(run.Crew, player)
			runs[player] = run
			send(run)
			return nil
		end
	end
	local run = createRun(player, place)
	runs[player] = run
	send(run)
	return nil
end

--[[
	Starts the robbery of the crew the player leads, or one alone where the player is.
	Returns why not when it can't.
]]
function Module:Begin(player: Player): string?
	local run = runs[player]
	if run then
		return if run.Round == 0 and run.Crew[1] == player then launch(run) else nil
	end
	local place = getConfig().FindPlace(player)
	if not place or escaping[player] then
		return nil
	end
	return launch(createRun(player, place))
end

-- The leader takes the crew out with the take so far. Anyone else only leaves the crew.
function Module:Stop(player: Player)
	local run = runs[player]
	if not run then
		return
	elseif run.Crew[1] == player and run.Take > 0 then
		escape(run)
	else
		drop(player, run, "🎭 You left with nothing.")
	end
end

-- Repeats the next shape of the pattern, when it is this player's turn.
function Module:Press(player: Player, shape: unknown)
	local run = runs[player]
	-- Nobody can have repeated it while it was still being shown.
	if not run or run.Round == 0 or os.clock() < run.HiddenAt then
		return
	end
	local index = run.Typed + 1
	if run.Crew[RobberyTypes.getTurn(index, run.Round, #run.Crew)] ~= player then
		return
	end
	if run.Pattern[index] ~= shape then
		run.EndsAt -= WRONG_SECONDS
		notify(run.Crew, `🎭 Wrong shape. That cost {WRONG_SECONDS} seconds.`)
		showPattern(run)
		return
	end
	run.Typed = index
	if index < #run.Pattern then
		send(run, player)
		return
	end
	local place = run.Place
	run.Take = math.floor(place.Reward * run.Round / place.RoundCount)
	if run.Round == place.RoundCount then
		escape(run)
		return
	end
	run.Round += 1
	showPattern(run)
end

local function check(run: Run)
	for _, member in table.clone(run.Crew) do
		-- Dropping one can end it for the others.
		if
			runs[member] == run
			and not Reach.isNear(member, run.Place.Position, RobberyTypes.Distance)
		then
			drop(member, run, "🎭 You left the loot behind.")
		end
	end
	if run.Round > 0 and #run.Crew > 0 and os.clock() > run.EndsAt then
		fail(run, "🎭 Out of time. Everything locked itself again.")
	end
end

function Module:HandleRequest(player: Player, action: unknown, shape: unknown)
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
	elseif action == "Press" then
		Module:Press(player, shape)
	end
end

function Module:Start()
	RobberyNetwork.Request.OnServerEvent:Connect(function(player, action, shape)
		Module:HandleRequest(player, action, shape)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local run = runs[player]
		if run then
			drop(player, run, "🎭 You left the loot behind.")
		end
	end)
	task.spawn(function()
		while true do
			task.wait(CHECK_SECONDS)
			local checked = {} :: { [Run]: boolean? }
			for _, run in table.clone(runs) :: { [Player]: Run } do
				if not checked[run] then
					checked[run] = true
					check(run)
				end
			end
		end
	end)
end

return Module

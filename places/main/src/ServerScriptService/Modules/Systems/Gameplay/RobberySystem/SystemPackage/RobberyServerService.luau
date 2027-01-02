--!strict

--[[
	Robberies. The player repeats patterns to open a till, and each one adds to the
	take. They can run with what they have at any time, and are paid once they get away.
	Some places need a crew, who take turns with the shapes and each get the full take.
	Every press is checked here, and so are the time and where each player is.
	In a place with a vault the patterns only open the way to it: the crew then uses
	switches together, takes the loot inside, and gets out before the time is up.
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
	-- How long the place has nothing left, in seconds.
	Cooldown: number,
	Difficulty: string?,
	Vault: {
		SwitchSeconds: number,
		GrabSeconds: number,
		LootCount: number,
		-- In studs from Position. Farther than this is out of the building.
		Radius: number,
	}?,
}
export type Stage = "Started" | "Fled" | "Escaped" | "Failed"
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
	-- Puts the switches or the loot in the world, or takes everything away again.
	SetScene: (place: Place, scene: ("Switch" | "Grab")?) -> (),
	Notify: (player: Player, message: string) -> (),
	OnChanged: (player: Player) -> (),
}
type Run = {
	Place: Place,
	-- The first one leads.
	Crew: { Player },
	Step: RobberyTypes.Step,
	Round: number,
	Take: number,
	Pattern: { number },
	Typed: number,
	-- In os.clock().
	HiddenAt: number,
	EndsAt: number,
	-- The switch each player used last, and when.
	Switched: { [Player]: { Index: number, At: number }? },
	Taken: { [number]: boolean? },
	TakenCount: number,
	-- When each player can take more loot.
	FreeAt: { [Player]: number? },
}

const PLAYER_COOLDOWN = 10 * 60
const CHECK_SECONDS = 0.5
const WRONG_SECONDS = 5
-- How close together the crew uses the switches, and how long loot takes to pack.
const TOGETHER_SECONDS, PACK_SECONDS = 6, 2.5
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
	when a player flees with the loot, and when they get away or fail.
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
	return (run ~= nil and run.Step ~= "Gather") or escaping[player] == true
end

local function countSwitched(run: Run): number
	local count = 0
	for _, member in run.Crew do
		local switched = run.Switched[member]
		count += if switched and os.clock() - switched.At <= TOGETHER_SECONDS then 1 else 0
	end
	return count
end

-- skipped already has this on their screen.
local function send(run: Run, skipped: Player?)
	local place, vault = run.Place, run.Place.Vault
	local clockOffset = workspace:GetServerTimeNow() - os.clock()
	local crew = {}
	for index, member in run.Crew do
		crew[index] = { Name = member.DisplayName, UserId = member.UserId }
	end
	local view: RobberyTypes.View = {
		Name = place.Name,
		Position = place.Position,
		Reward = place.Reward,
		Difficulty = place.Difficulty,
		Step = run.Step,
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
		Done = if run.Step == "Switch" then countSwitched(run) else run.TakenCount,
		Needed = if run.Step == "Grab" and vault then vault.LootCount else #run.Crew,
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

local function clearScene(run: Run)
	if run.Place.Vault and #run.Crew == 0 and run.Step ~= "Gather" then
		getConfig().SetScene(run.Place, nil)
	end
end

-- Takes everyone out of the run, and returns who they were.
local function close(run: Run): { Player }
	local crew = run.Crew
	run.Crew = {}
	clearScene(run)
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

local function startGetaway(player: Player, run: Run)
	local place = run.Place
	escaping[player] = true
	local hasStarted = getConfig().StartGetaway(player, place, run.Take, function(isDone)
		escaping[player] = nil
		report({ player }, place, if isDone then "Escaped" else "Failed")
	end)
	if not hasStarted then
		escaping[player] = nil
		notify({ player }, "🎭 There was no way out with the loot.")
		report({ player }, place, "Failed")
		return
	end
	report({ player }, place, "Fled")
end

-- Everyone runs with the take.
local function escape(run: Run)
	for _, member in close(run) do
		startGetaway(member, run)
	end
end

local function remove(player: Player, run: Run)
	local index = table.find(run.Crew, player)
	if index then
		table.remove(run.Crew, index)
	end
	runs[player] = nil
	RobberyNetwork.Changed:FireClient(player, nil)
	clearScene(run)
end

-- One player is out, with nothing. The others go on while there are enough of them.
local function drop(player: Player, run: Run, message: string)
	remove(player, run)
	if run.Step == "Gather" then
		send(run)
		return
	end
	notify({ player }, message)
	report({ player }, run.Place, "Failed")
	if #run.Crew == 0 then
		return
	elseif run.Step == "Grab" or (run.Step == "Switch" and #run.Crew >= run.Place.MinCrew) then
		notify(run.Crew, `🎭 {player.DisplayName} is out. Keep going!`)
		send(run)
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
	placeReadyAt[place.Id] = os.time() + place.Cooldown
	for _, member in run.Crew do
		local state = getConfig().GetState(member)
		if state then
			state.NextRobberyAt = os.time() + PLAYER_COOLDOWN
		end
		runs[member] = run
		getConfig().OnChanged(member)
	end
	run.Step = "Pattern"
	run.EndsAt = os.clock() + place.Seconds
	showPattern(run)
	report(table.clone(run.Crew), place, "Started")
	return nil
end

local function createRun(player: Player, place: Place): Run
	return {
		Place = place,
		Crew = { player },
		Step = "Gather",
		Round = 1,
		Take = 0,
		Pattern = {},
		Typed = 0,
		HiddenAt = 0,
		EndsAt = 0,
		Switched = {},
		Taken = {},
		TakenCount = 0,
		FreeAt = {},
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
		if run.Place.Id == place.Id and run.Step == "Gather" then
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
		return if run.Step == "Gather" and run.Crew[1] == player then launch(run) else nil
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
	-- Past the patterns, the way out is the door.
	if not run or run.Step == "Switch" or run.Step == "Grab" then
		return
	elseif run.Crew[1] == player and run.Take > 0 then
		escape(run)
	else
		drop(player, run, "🎭 You left with nothing.")
	end
end

local function startStep(run: Run, step: "Switch" | "Grab", seconds: number)
	run.Step = step
	run.EndsAt = os.clock() + seconds
	getConfig().SetScene(run.Place, step)
	send(run)
end

-- Repeats the next shape of the pattern, when it is this player's turn.
function Module:Press(player: Player, shape: unknown)
	local run = runs[player]
	-- Nobody can have repeated it while it was still being shown.
	if not run or run.Step ~= "Pattern" or os.clock() < run.HiddenAt then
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
	local isLast = run.Round == place.RoundCount
	if place.Vault and isLast then
		startStep(run, "Switch", place.Vault.SwitchSeconds)
		return
	elseif not place.Vault then
		run.Take = math.floor(place.Reward * run.Round / place.RoundCount)
	end
	if isLast then
		escape(run)
		return
	end
	run.Round += 1
	showPattern(run)
end

local function useSwitch(player: Player, run: Run, index: number, seconds: number): string?
	for _, member in run.Crew do
		local switched = run.Switched[member]
		if
			member ~= player
			and switched
			and switched.Index == index
			and os.clock() - switched.At <= TOGETHER_SECONDS
		then
			return `🎭 {member.DisplayName} has this one. Use another.`
		end
	end
	run.Switched[player] = { Index = index, At = os.clock() }
	if countSwitched(run) == #run.Crew then
		notify(run.Crew, "🎭 The vault is open! Grab the cash, then get out of the bank.")
		startStep(run, "Grab", seconds)
		return nil
	end
	send(run)
	return `🎭 The others have {TOGETHER_SECONDS} seconds to use theirs!`
end

local function takeLoot(player: Player, run: Run, index: number, lootCount: number): string?
	if run.Taken[index] then
		return nil
	elseif os.clock() < (run.FreeAt[player] or 0) then
		return "🎭 You're still packing the last one."
	end
	run.Taken[index] = true
	run.TakenCount += 1
	run.FreeAt[player] = os.clock() + PACK_SECONDS
	run.Take = math.floor(run.Place.Reward * run.TakenCount / lootCount)
	send(run)
	return nil
end

--[[
	Uses a switch or takes loot. The caller checks that the player is next to it. Returns
	whether it is used up, and a message when there is one.
]]
function Module:UseSpot(player: Player, place: Place, index: number): (boolean, string?)
	local run = runs[player]
	local vault = place.Vault
	if not run or run.Place.Id ~= place.Id or not vault then
		return false, "🎭 Only the crew that's robbing this place can use it."
	elseif run.Step == "Switch" then
		return false, useSwitch(player, run, index, vault.GrabSeconds)
	elseif run.Step == "Grab" then
		local problem = takeLoot(player, run, index, vault.LootCount)
		return run.Taken[index] == true, problem
	end
	return false, nil
end

local function check(run: Run)
	local vault = run.Place.Vault
	local isInside = run.Step == "Switch" or run.Step == "Grab"
	local distance = if vault and isInside then vault.Radius else RobberyTypes.Distance
	for _, member in table.clone(run.Crew) do
		-- Dropping one can end it for the others.
		if runs[member] ~= run or Reach.isNear(member, run.Place.Position, distance) then
			continue
		end
		if run.Step == "Grab" and run.Take > 0 and Reach.getPosition(member) then
			remove(member, run)
			startGetaway(member, run)
			send(run)
		else
			drop(member, run, "🎭 You left the loot behind.")
		end
	end
	if run.Step ~= "Gather" and #run.Crew > 0 and os.clock() > run.EndsAt then
		fail(run, "🎭 Out of time. Everything locked itself again.")
	elseif run.Step == "Switch" then
		-- Switches stop counting after a while.
		send(run)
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

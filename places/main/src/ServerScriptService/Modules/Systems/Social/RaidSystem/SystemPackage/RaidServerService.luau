--!strict

--[[
	Raids between two gangs on this server, one at a time. A raid is announced first. Then
	the attackers carry crates from the headquarters to a flag nearby, and the defenders make
	them drop those and bring them back. Money moves once, when it is over, so a server that
	stops in the middle takes nothing from anyone.
]]

const Players = game:GetService("Players")

const GangRules =
	require("@game/ServerScriptService/Modules/Systems/Social/GangSystem/SystemPackage/GangRules")
const RaidNetwork = require("./RaidNetwork")
const RaidRules = require("./RaidRules")
const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

type Gang = GangRules.Gang
export type Crate = {
	State: "Home" | "Carried" | "Dropped" | "Taken",
	Carrier: Player?,
	-- In os.clock() time.
	DroppedAt: number,
}
export type Raid = {
	Phase: "Warning" | "Raid",
	Attacker: Gang,
	Defender: Gang,
	-- In os.clock() time.
	EndsAt: number,
	CrateValue: number,
	Crates: { Crate },
}
export type Config = {
	GetPlayers: () -> { Player },
	GetGang: (player: Player) -> Gang?,
	GetHeadquartersName: (id: string) -> string,
	-- Saves that the raid happens. Returns what is wrong if it can't.
	BeginAsync: (attackerId: string, defenderId: string) -> string?,
	-- Returns how much there was to take.
	TakeAsync: (fromId: string, toId: string, amount: number) -> number,
	-- Why the player can't take part right now, or nil when they can.
	GetAbsence: (player: Player) -> string?,
	-- Why the player's hands aren't free, or nil when they are.
	GetBurden: (player: Player) -> string?,
	IsAtFlag: (player: Player, raid: Raid) -> boolean,
	-- False once a carrier is somewhere the crate would be lost.
	IsInReach: (player: Player, raid: Raid) -> boolean,
	Notify: (player: Player, message: string) -> (),
	-- Called after a crate changes, while its carrier still stands where it happened.
	OnCrateChanged: (index: number, crate: Crate, raid: Raid, oldCarrier: Player?) -> (),
	-- When a raid starts, changes its phase, loses a crate, or is over (nil).
	OnChanged: (raid: Raid?) -> (),
}

const STEP_SECONDS = 0.25
-- A crate nobody picks up goes back by itself.
const RETURN_SECONDS = 30
-- After a hit, the carrier's hands are off crates for this long.
const STUN_SECONDS = 5

local Module = {}

local config = nil :: Config?
local raid = nil :: Raid?
local isStarting = false
local stunnedUntil = {} :: { [Player]: number? }
local finishListeners = {} :: { (raid: Raid, taken: number, kept: number) -> () }
local limiter = RateLimiter.new(4)

local function getConfig(): Config
	if not config then
		error("RaidServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
end

--[[
	Runs the listener when a raid is over, with how many crates were taken and how many kept.
	Nobody keeps any in a raid that one side walked out of.
]]
function Module:ObserveFinished(listener: (raid: Raid, taken: number, kept: number) -> ())
	table.insert(finishListeners, listener)
end

function Module:GetRaid(): Raid?
	return raid
end

local function getPeople(gangId: string): { Player }
	local people = {}
	for _, player in getConfig().GetPlayers() do
		local gang = getConfig().GetGang(player)
		if gang and gang.Id == gangId then
			table.insert(people, player)
		end
	end
	return people
end

local function notifyGang(gangId: string, message: string)
	for _, player in getPeople(gangId) do
		getConfig().Notify(player, message)
	end
end

-- Whether the two are on different sides of the raid that is on.
function Module:AreOpponents(first: Player, second: Player): boolean
	local now = raid
	if not now or now.Phase ~= "Raid" then
		return false
	end
	local firstGang, secondGang = getConfig().GetGang(first), getConfig().GetGang(second)
	if not firstGang or not secondGang then
		return false
	end
	local attacker, defender = now.Attacker.Id, now.Defender.Id
	return firstGang.Id == attacker and secondGang.Id == defender
		or firstGang.Id == defender and secondGang.Id == attacker
end

local function getObstacle(attacker: Gang, defender: Gang): string?
	if raid or isStarting then
		return "Another raid is going on"
	end
	return RaidRules.getObstacle(
		attacker,
		defender,
		#getPeople(attacker.Id),
		#getPeople(defender.Id),
		os.time()
	)
end

-- Every other gang here that has a headquarters.
function Module:GetRivals(player: Player): { RaidRules.Rival }
	local own = getConfig().GetGang(player)
	local rivals, isKnown = {} :: { RaidRules.Rival }, {}
	for _, other in getConfig().GetPlayers() do
		local gang = getConfig().GetGang(other)
		local id = gang and gang.Headquarters
		if not own or not gang or not id or gang.Id == own.Id or isKnown[gang.Id] then
			continue
		end
		isKnown[gang.Id] = true
		table.insert(rivals, {
			Id = gang.Id,
			Name = gang.Name,
			Emblem = gang.Emblem,
			Headquarters = getConfig().GetHeadquartersName(id),
			People = #getPeople(gang.Id),
			Problem = getObstacle(own, gang),
		})
	end
	return rivals
end

-- Announces a raid. Returns a message when it can't start.
function Module:StartAsync(player: Player, gangId: unknown): string?
	local settings = getConfig()
	local own, rival = settings.GetGang(player), nil :: Gang?
	for _, other in getConfig().GetPlayers() do
		local gang = settings.GetGang(other)
		rival = if gang and gang.Id == gangId then gang else rival
	end
	if not own or not rival or own.Id == rival.Id then
		return "They aren't here anymore."
	elseif not GangRules.isAllowed(own, player.UserId, "Raid") then
		return `Only the rank of {GangRules.getNeededRank(own, "Raid")} and up can start raids.`
	end
	local obstacle = getObstacle(own, rival)
	if obstacle then
		return `{obstacle}.`
	end
	isStarting = true
	local isDone, problem = pcall(settings.BeginAsync, own.Id, rival.Id)
	isStarting = false
	if not isDone or problem then
		return if isDone then problem else "The raid couldn't start. Try again in a minute."
	end
	local crates = {} :: { Crate }
	for index = 1, RaidRules.Crates do
		crates[index] = { State = "Home", DroppedAt = 0 }
	end
	local new: Raid = {
		Phase = "Warning",
		Attacker = own,
		Defender = rival,
		EndsAt = os.clock() + RaidRules.WarningSeconds,
		CrateValue = RaidRules.getCrateValue(rival.Funds),
		Crates = crates,
	}
	raid = new
	for index, crate in crates do
		settings.OnCrateChanged(index, crate, new, nil)
	end
	settings.OnChanged(new)
	local minutes = RaidRules.WarningSeconds / 60
	notifyGang(
		rival.Id,
		`🚨 {own.Name} raids your headquarters in {minutes} minutes! Get there and guard the crates.`
	)
	notifyGang(
		own.Id,
		`🚨 You raid {rival.Name} in {minutes} minutes. Meet at their headquarters.`
	)
	return nil
end

local function setCrate(index: number, state: string, carrier: Player?)
	local now = raid
	if not now then
		return
	end
	local crate = now.Crates[index]
	local oldCarrier = crate.Carrier
	crate.State, crate.Carrier, crate.DroppedAt = state :: any, carrier, os.clock()
	getConfig().OnCrateChanged(index, crate, now, oldCarrier)
end

local function findCarried(player: Player): number?
	local crates: { Crate } = if raid then raid.Crates else {}
	for index, crate in crates do
		if crate.Carrier == player then
			return index
		end
	end
	return nil
end

local function countTaken(now: Raid): number
	local count = 0
	for _, crate in now.Crates do
		count += if crate.State == "Taken" then 1 else 0
	end
	return count
end

local function finish(now: Raid, isAbandoned: boolean)
	local count = countTaken(now)
	for index, crate in now.Crates do
		if crate.Carrier then
			-- Out of their arms, and not back on the ground.
			setCrate(index, "Taken")
		end
	end
	raid = nil
	local settings = getConfig()
	settings.OnChanged(nil)
	for _, listener in finishListeners do
		listener(now, count, if isAbandoned then 0 else #now.Crates - count)
	end
	local attacker, defender = now.Attacker, now.Defender
	if count == 0 then
		notifyGang(attacker.Id, `🚨 The raid is over. {defender.Name} kept every crate.`)
		notifyGang(defender.Id, `🚨 The raid is over. You kept every crate from {attacker.Name}!`)
		return
	end
	task.spawn(function()
		local amount = settings.TakeAsync(defender.Id, attacker.Id, count * now.CrateValue)
		local text = `{count} of {#now.Crates} crates, worth {formatMoney(amount)}`
		notifyGang(attacker.Id, `🚨 The raid is over. Your gang took {text}.`)
		notifyGang(
			defender.Id,
			`🚨 The raid is over. {attacker.Name} took {text}. You're safe for now.`
		)
	end)
end

-- Takes a crate, or brings back one that was dropped. May return a message.
function Module:UseCrate(player: Player, index: number): string?
	local now, gang = raid, getConfig().GetGang(player)
	local crate = now and now.Crates[index]
	if not now or not crate or not gang then
		return "This belongs to a gang."
	elseif gang.Id ~= now.Attacker.Id and gang.Id ~= now.Defender.Id then
		return "This raid is between two other gangs."
	elseif now.Phase == "Warning" then
		return "The raid hasn't started yet."
	end
	local absence = getConfig().GetAbsence(player)
	if absence then
		return absence
	elseif gang.Id == now.Defender.Id then
		if crate.State ~= "Dropped" then
			return "Keep your rivals away from your crates."
		end
		setCrate(index, "Home")
		return "📦 The crate is back where it belongs."
	elseif crate.State == "Carried" or crate.State == "Taken" then
		return nil
	elseif findCarried(player) then
		return "You can carry one crate at a time."
	elseif os.clock() < (stunnedUntil[player] or 0) then
		return "You were just hit. Catch your breath."
	end
	local burden = getConfig().GetBurden(player)
	if burden then
		return burden
	end
	setCrate(index, "Carried", player)
	return "📦 Carry it to the flag!"
end

-- Call it when someone is hit. They drop what they carry.
function Module:OnHit(player: Player)
	local index = findCarried(player)
	if index then
		stunnedUntil[player] = os.clock() + STUN_SECONDS
		setCrate(index, "Dropped")
		getConfig().Notify(player, "📦 You dropped the crate!")
	end
end

local function moveCrates(now: Raid)
	local settings = getConfig()
	for index, crate in now.Crates do
		local carrier = crate.Carrier
		if carrier then
			local gang = settings.GetGang(carrier)
			if not gang or gang.Id ~= now.Attacker.Id or not settings.IsInReach(carrier, now) then
				setCrate(index, "Home")
			elseif settings.GetAbsence(carrier) then
				setCrate(index, "Dropped")
			elseif settings.IsAtFlag(carrier, now) then
				setCrate(index, "Taken")
				settings.OnChanged(now)
				local taken = `{countTaken(now)} of {#now.Crates}`
				notifyGang(now.Attacker.Id, `📦 {taken} crates are yours.`)
				notifyGang(
					now.Defender.Id,
					`📦 {now.Attacker.Name} got away with {taken} crates.`
				)
			end
		elseif crate.State == "Dropped" and os.clock() - crate.DroppedAt > RETURN_SECONDS then
			setCrate(index, "Home")
		end
	end
end

function Module:Step()
	local now = raid
	if not now then
		return
	end
	if now.Phase == "Raid" then
		moveCrates(now)
	end
	-- Nobody loses anything to a raid they aren't there for.
	local isAbandoned = #getPeople(now.Attacker.Id) == 0 or #getPeople(now.Defender.Id) == 0
	local isTimeOver = os.clock() >= now.EndsAt
	if isAbandoned or countTaken(now) == #now.Crates or isTimeOver and now.Phase == "Raid" then
		finish(now, isAbandoned)
	elseif isTimeOver then
		now.Phase = "Raid"
		now.EndsAt = os.clock() + RaidRules.RaidSeconds
		getConfig().OnChanged(now)
		notifyGang(now.Attacker.Id, "🚨 The raid is on! Carry their crates to the flag.")
		notifyGang(
			now.Defender.Id,
			"🚨 The raid is on! Hit whoever carries a crate to make them drop it."
		)
	end
end

function Module:Start()
	RaidNetwork.Request.OnServerEvent:Connect(function(player, action, gangId)
		if not limiter:Allow(player) then
			return
		end
		if action == "Start" then
			local message = Module:StartAsync(player, gangId)
			if message then
				getConfig().Notify(player, message)
			end
		end
		RaidNetwork.Changed:FireClient(player, Module:GetRivals(player))
	end)
	Players.PlayerRemoving:Connect(function(player)
		stunnedUntil[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(STEP_SECONDS)
			Module:Step()
		end
	end)
end

return Module

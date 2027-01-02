--!strict

--[[
	Neighborhoods that gangs capture and hold. Who holds what is one saved record that every
	server shares, while a capture itself happens on a single server.
]]

const TerritoryRules = require("./TerritoryRules")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

type Contest = TerritoryRules.Contest
type Gang = TerritoryRules.Gang
type Holdings = TerritoryRules.Holdings
-- What everyone may see of a neighborhood.
export type State = {
	Holder: TerritoryRules.Holder?,
	Contest: Contest,
	Status: TerritoryRules.Status,
}
-- What a gang gets out of territory.
export type Event = "Captured" | "Paid"
export type Config = {
	Ids: { string },
	-- What one neighborhood pays this gang each time.
	GetPay: (gangId: string) -> number,
	-- Everyone at the flag who belongs to a gang and may take part.
	GetPeople: (id: string) -> { Player },
	-- Nil for someone without a gang.
	GetGang: (player: Player) -> Gang?,
	-- The ids of all gangs with somebody on this server.
	GetGangIds: () -> { string },
	-- False until the saved record can be reached.
	IsReady: () -> boolean,
	ReadAsync: () -> (boolean, any),
	-- As GangStore.updateAsync.
	UpdateAsync: (change: (old: any) -> any) -> boolean,
	AddFundsAsync: (gangId: string, amount: number) -> boolean,
	-- Tells everyone of a gang on this server.
	NotifyGang: (gangId: string, message: string) -> (),
	GetName: (id: string) -> string,
	OnChanged: (id: string, state: State) -> (),
}

const STEP_SECONDS = 0.5
const CHECK_SECONDS = 30
-- A gang hears about an attack on the same place once in this long.
const WARN_SECONDS = 60

local Module = {}

local config = nil :: Config?
local holdings = TerritoryRules.create()
local contests = {} :: { [string]: Contest }
local warnedAt = {} :: { [string]: number? }
local isSaving = {} :: { [string]: boolean? }
local earnListeners = {} :: { (gangId: string, event: Event, count: number) -> () }
local taking = {} :: { [Player]: string? }

local function getConfig(): Config
	if not config then
		error("TerritoryServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
	for _, id in newConfig.Ids do
		contests[id] = { Progress = 0 }
	end
end

-- Runs the listener when a gang takes a neighborhood, and when some pay it.
function Module:ObserveEarned(listener: (gangId: string, event: Event, count: number) -> ())
	table.insert(earnListeners, listener)
end

local function report(gangId: string, event: Event, count: number)
	for _, listener in earnListeners do
		listener(gangId, event, count)
	end
end

-- The neighborhood whose flag the player is fighting over right now, if any.
function Module:GetContested(player: Player): string?
	return taking[player]
end

-- Why this gang can't capture a neighborhood now, or nil when it can.
function Module:GetObstacle(id: string, gangId: string): string?
	return TerritoryRules.getObstacle(holdings, id, gangId, os.time())
end

-- What is saved now, unless something newer is known already.
local function accept(saved: Holdings?)
	if saved and saved.Version >= holdings.Version then
		holdings = saved
	end
end

-- Returns what the change made of the record, or nil if it changed nothing.
local function changeAsync(change: (old: Holdings) -> Holdings?): Holdings?
	local changed = nil :: Holdings?
	local isDone = getConfig().UpdateAsync(function(old)
		changed = change(old or TerritoryRules.create())
		return changed
	end)
	if not isDone then
		return nil
	end
	accept(changed)
	return changed
end

local function captureAsync(id: string, gang: Gang)
	local settings = getConfig()
	local old = holdings.Holders[id]
	local changed = changeAsync(function(saved)
		return TerritoryRules.capture(saved, id, gang, os.time())
	end)
	contests[id] = { Progress = 0 }
	local name = settings.GetName(id)
	if not changed then
		-- Another server was faster, or the save service is down.
		Module:RefreshAsync()
		settings.NotifyGang(
			gang.Id,
			`🚩 {name} couldn't be taken. Look at its flag, and try again.`
		)
		return
	end
	report(gang.Id, "Captured", 1)
	settings.NotifyGang(gang.Id, `🚩 {name} is yours! It pays your gang while you hold it.`)
	if old then
		settings.NotifyGang(old.GangId, `🚩 {gang.Name} took {name} from your gang.`)
	end
end

local function update(id: string, seconds: number)
	local settings = getConfig()
	local holder = holdings.Holders[id]
	local present, gangs = {} :: { [string]: number }, {} :: { [string]: Gang }
	for _, player in settings.GetPeople(id) do
		local gang = settings.GetGang(player)
		local obstacle = gang and Module:GetObstacle(id, gang.Id)
		if gang and (not obstacle or obstacle == "Ours") then
			present[gang.Id] = (present[gang.Id] or 0) + 1
			gangs[gang.Id] = gang
			taking[player] = id
		end
	end
	local contest = contests[id]
	local status: TerritoryRules.Status = "Quiet"
	if isSaving[id] then
		status = "Rising"
	else
		local hadStarted = contest.Progress > 0
		contest, status = TerritoryRules.step(contest, present, holder and holder.GangId, seconds)
		contests[id] = contest
		local challenger = contest.GangId and gangs[contest.GangId]
		local now = os.clock()
		if
			holder
			and challenger
			and not hadStarted
			and now - (warnedAt[id] or -math.huge) > WARN_SECONDS
		then
			warnedAt[id] = now
			settings.NotifyGang(
				holder.GangId,
				`🚩 {challenger.Name} is taking {settings.GetName(id)}! Stand at the flag to stop them.`
			)
		end
		if challenger and contest.Progress >= 1 then
			isSaving[id] = true
			task.spawn(function()
				local isDone, problem = (pcall :: any)(captureAsync, id, challenger)
				isSaving[id] = nil
				if not isDone then
					contests[id] = { Progress = 0 }
					warn(`[Territory] Capturing {id} failed: {problem}`)
				end
			end)
		end
	end
	settings.OnChanged(id, { Holder = holdings.Holders[id], Contest = contest, Status = status })
end

-- Moves every capture on by this much time.
function Module:Step(seconds: number)
	table.clear(taking)
	for _, id in getConfig().Ids do
		update(id, seconds)
	end
end

function Module:RefreshAsync()
	local isDone, saved = getConfig().ReadAsync()
	if isDone then
		accept(saved)
	end
end

--[[
	Pays the gangs that are here for what they have held long enough. The record is marked
	first: a crash in between costs one payment, where the other order could pay twice.
]]
function Module:PayAsync()
	local settings = getConfig()
	for _, gangId in settings.GetGangIds() do
		-- Most of the time nothing is due, and then nothing is saved.
		if not TerritoryRules.collect(holdings, gangId, os.time()) then
			continue
		end
		local count = 0
		local changed = changeAsync(function(saved)
			local new, due = TerritoryRules.collect(saved, gangId, os.time())
			count = due
			return new
		end)
		local amount = count * settings.GetPay(gangId)
		if changed and settings.AddFundsAsync(gangId, amount) then
			report(gangId, "Paid", count)
			settings.NotifyGang(
				gangId,
				`🚩 Your territory paid {formatMoney(amount)} into the gang's funds.`
			)
		end
	end
end

-- Call it when a gang changes its look, or is gone.
function Module:FollowAsync(gang: Gang, isGone: boolean)
	if TerritoryRules.follow(holdings, gang, isGone) then
		changeAsync(function(saved)
			return TerritoryRules.follow(saved, gang, isGone)
		end)
	end
end

function Module:Start()
	task.spawn(function()
		while true do
			Module:Step(task.wait(STEP_SECONDS))
		end
	end)
	task.spawn(function()
		while not getConfig().IsReady() do
			task.wait(1)
		end
		while true do
			Module:RefreshAsync()
			Module:PayAsync()
			task.wait(CHECK_SECONDS)
		end
	end)
end

return Module

--!strict

--[[
	Collects what gangs do on this server, and saves it with the gang every so often rather
	than each time.
]]

const GangProgress = require("./GangProgress")
const GangRules = require("./GangRules")

type Gang = GangRules.Gang
export type Config = {
	GetGang: (player: Player) -> Gang?,
	-- As GangServerService.ChangeAsync.
	ChangeAsync: (
		gangId: string,
		change: (gang: Gang) -> (Gang?, string?)
	) -> (Gang?, string?, boolean),
	-- After it is saved. The gang as it was, and as it is now.
	OnSaved: (old: Gang, new: Gang) -> (),
}

const SAVE_SECONDS = 30
-- Two members work together when each finishes something within this long.
const TOGETHER_SECONDS = 600

local Module = {}

local config = nil :: Config?
local pending = {} :: { [string]: GangProgress.Counts? }
-- When each member last finished something, in os.clock() time.
local workedAt = {} :: { [string]: { [number]: number } }

local function getConfig(): Config
	if not config then
		error("GangProgressServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
end

-- Counts something a whole gang did.
function Module:Add(gangId: string, activity: GangProgress.Activity, count: number)
	local counts: GangProgress.Counts = pending[gangId] or {}
	counts[activity] = (counts[activity] or 0) + count
	pending[gangId] = counts
end

-- Counts something that one player did, if they are in a gang.
function Module:AddWork(player: Player, activity: GangProgress.Activity)
	local gang = getConfig().GetGang(player)
	if not gang then
		return
	end
	Module:Add(gang.Id, activity, 1)
	local now = os.clock()
	local times: { [number]: number } = workedAt[gang.Id] or {}
	for userId, time in times do
		if userId ~= player.UserId and now - time <= TOGETHER_SECONDS then
			Module:Add(gang.Id, "Together", 1)
			break
		end
	end
	times[player.UserId] = now
	workedAt[gang.Id] = times
end

local function saveOneAsync(gangId: string, counts: GangProgress.Counts)
	local before = nil :: Gang?
	local changed, _, hasAnswer = getConfig().ChangeAsync(gangId, function(gang)
		before = gang
		return GangProgress.add(gang, counts, os.time())
	end)
	if changed and before then
		getConfig().OnSaved(before, changed)
	elseif not hasAnswer then
		-- Tried again later. Meanwhile, there may be more.
		for activity, count in counts do
			Module:Add(gangId, activity :: GangProgress.Activity, count)
		end
	end
end

function Module:SaveAsync()
	local saving = pending
	pending = {}
	for gangId, counts in saving do
		saveOneAsync(gangId, counts :: GangProgress.Counts)
	end
end

function Module:Start()
	task.spawn(function()
		while true do
			task.wait(SAVE_SECONDS)
			Module:SaveAsync()
		end
	end)
	game:BindToClose(function()
		Module:SaveAsync()
	end)
end

return Module

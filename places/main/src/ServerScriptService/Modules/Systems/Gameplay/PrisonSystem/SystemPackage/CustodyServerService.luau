--!strict

--[[
	Who is in custody, and for how long. The end is kept in the save as a real time, so it
	also passes while the player is away, and nobody can be stuck: once it is over they are
	let out even if they never ask.
]]

-- SentenceEndsAt is in os.time(), and 0 for someone who is free.
export type Record = { SentenceEndsAt: number }
export type Config = {
	-- The player's saved record, or nil while it can't be changed.
	GetRecord: (player: Player) -> Record?,
	OnArrested: (player: Player) -> (),
	-- endsAt is nil once the player is free.
	OnChanged: (player: Player, endsAt: number?) -> (),
	-- Runs once each time the player is let out.
	OnReleased: (player: Player) -> (),
}

-- How long after their time a player can stay before they are let out anyway.
const STAY_SECONDS = 30

local Module = {}

local config = nil :: Config?

local function getConfig(): Config
	if not config then
		error("CustodyServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
end

local function getRecord(player: Player): Record?
	local record = getConfig().GetRecord(player)
	return if record and record.SentenceEndsAt > 0 then record else nil
end

function Module:IsHeld(player: Player): boolean
	return getRecord(player) ~= nil
end

-- Someone who is held already is not held for longer.
function Module:Arrest(player: Player, seconds: number)
	local record = getConfig().GetRecord(player)
	if not record or record.SentenceEndsAt > 0 then
		return
	end
	record.SentenceEndsAt = os.time() + seconds
	getConfig().OnArrested(player)
	getConfig().OnChanged(player, record.SentenceEndsAt)
end

-- Takes time off, and returns how many seconds that were.
function Module:Reduce(player: Player, seconds: number): number
	local record = getRecord(player)
	if not record then
		return 0
	end
	local removed = math.clamp(record.SentenceEndsAt - os.time(), 0, seconds)
	record.SentenceEndsAt -= removed
	getConfig().OnChanged(player, record.SentenceEndsAt)
	return removed
end

-- Lets the player out if their time is over, and returns whether it is.
function Module:Release(player: Player): boolean
	local record = getRecord(player)
	if not record or os.time() < record.SentenceEndsAt then
		return false
	end
	record.SentenceEndsAt = 0
	getConfig().OnChanged(player, nil)
	getConfig().OnReleased(player)
	return true
end

-- Call it now and then for every player, and once their save has loaded.
function Module:Update(player: Player)
	local record = getRecord(player)
	if not record then
		return
	end
	if os.time() >= record.SentenceEndsAt + STAY_SECONDS then
		Module:Release(player)
	else
		getConfig().OnChanged(player, record.SentenceEndsAt)
	end
end

return Module

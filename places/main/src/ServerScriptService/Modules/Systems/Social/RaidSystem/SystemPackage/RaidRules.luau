--!strict

--[[
	Who may raid whom, and what it can cost. A raid takes a few crates from in front of a
	rival's headquarters, and each crate stands for a small part of the gang's money.
]]

-- The parts of a saved gang that matter here. Times are os.time().
type Gang = { Headquarters: string?, Funds: number, SafeUntil: number?, RaidReadyAt: number? }
-- What a player sees of another gang. Problem says why it can't be raided now.
export type Rival = {
	Id: string,
	Name: string,
	Emblem: string,
	Headquarters: string,
	People: number,
	Problem: string?,
}

local Module = {}

-- From the announcement until the crates can be taken, and how long they can be.
Module.WarningSeconds = 120
Module.RaidSeconds = 300
Module.Crates = 5
-- How much of the gang's money one crate is worth.
const CRATE_SHARE, MAX_CRATE = 0.02, 5000
const MIN_FUNDS = 10000
-- How long a raided gang is safe, and how long a gang waits between its own raids.
Module.SafeSeconds = 3600
Module.RestSeconds = 1800
const MAX_ODDS = 2

function Module.getCrateValue(funds: number): number
	return math.min(math.floor(funds * CRATE_SHARE), MAX_CRATE)
end

-- Why this raid can't start now, or nil when it can. The counts are of members on the server.
function Module.getObstacle(
	attacker: Gang,
	defender: Gang,
	attackers: number,
	defenders: number,
	now: number
): string?
	local rest = (attacker.RaidReadyAt or 0) - now
	local safe = (defender.SafeUntil or 0) - now
	if not attacker.Headquarters then
		return "Your gang needs a headquarters first"
	elseif not defender.Headquarters then
		return "They have no headquarters"
	elseif rest > 0 then
		return `Your gang can raid again in {math.ceil(rest / 60)} min`
	elseif safe > 0 then
		return `Safe for {math.ceil(safe / 60)} more min`
	elseif defender.Funds < MIN_FUNDS then
		return "They have too little to take"
	elseif defenders == 0 then
		return "None of them are here"
	elseif attackers > defenders * MAX_ODDS then
		return "Too few of them are here for a fair fight"
	end
	return nil
end

return Module

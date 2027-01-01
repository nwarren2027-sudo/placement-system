--!strict

const DAY_LENGTH = 24 * 60 -- real seconds in one game day
const START_CLOCK = 9
const LAMPS_ON, LAMPS_OFF = 18.3, 6.2

local Module = {}
Module.__index = Module

-- Workspace attribute holding the server time at which the first day began.
Module.StartAttribute = "DayStartedAt"

--[[
	The hour of the game day, from 0 up to 24, at a server time. Server and clients
	work it out from the same start, so nothing is sent while the day runs.
]]
function Module:GetClockTime(serverTime: number, startedAt: number): number
	return (START_CLOCK + (serverTime - startedAt) / DAY_LENGTH * 24) % 24
end

function Module:IsNight(clockTime: number): boolean
	return clockTime >= LAMPS_ON or clockTime < LAMPS_OFF
end

return Module

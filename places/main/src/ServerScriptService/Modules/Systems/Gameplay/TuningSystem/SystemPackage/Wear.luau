--!strict

-- How driving wears a car down.

-- Tires and brakes can change a car's velocity by this much per second. Faster is a jolt.
const DRIVING_CHANGE = 200
-- Curbs and uneven network updates jolt a car by up to this much.
const SAFE_JOLT = 25
const CRASH_SCALE = 0.35
const MAX_CRASH = 60
const STUDS_PER_POINT = 4000
const LEVEL = Vector3.new(1, 0, 1)

local Module = {}

--[[
	The condition lost when a car's velocity changes this much over this many seconds, and
	the jolt to pass in next time. A crash reaches the server spread over several updates,
	so the jolt adds up until driving alone could explain it.
]]
function Module.step(
	jolt: number,
	before: Vector3,
	after: Vector3,
	seconds: number
): (number, number)
	local change = ((after - before) * LEVEL).Magnitude
	local newJolt = math.max(jolt + change - DRIVING_CHANGE * seconds, 0)
	local harm = math.max(newJolt - SAFE_JOLT, 0) - math.max(jolt - SAFE_JOLT, 0)
	local crash = math.clamp(harm * CRASH_SCALE, 0, MAX_CRASH)
	return crash + (after * LEVEL).Magnitude * seconds / STUDS_PER_POINT, newJolt
end

return Module

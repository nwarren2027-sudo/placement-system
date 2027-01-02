--!strict

-- Which light a traffic signal shows. It follows the server's clock, so that every player
-- sees the same one and nothing is sent.

export type Light = "Red" | "Yellow" | "Green"

const CYCLE_SECONDS = 30
-- Shares of the cycle. Both streets of a crossing see red for a moment in between.
const GREEN_UNTIL, YELLOW_UNTIL = 0.38, 0.47

local Module = {}

-- Heading is where the traffic that the signal is for drives to. Streets that cross at a
-- right angle are half a cycle apart, and both directions of a street are the same.
function Module.getLight(serverTime: number, heading: Vector3): Light
	local turn = math.atan2(heading.X, heading.Z) / math.pi
	local phase = (serverTime / CYCLE_SECONDS + turn) % 1
	-- Opposite directions can come out a hair under one and a hair over zero.
	if phase > 1 - 1e-6 then
		phase = 0
	end
	return if phase < GREEN_UNTIL then "Green" elseif phase < YELLOW_UNTIL then "Yellow" else "Red"
end

return Module

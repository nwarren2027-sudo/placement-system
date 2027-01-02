--!strict

-- A marker sweeps back and forth, and a lift counts while it is in the middle.
export type View = {
	Reps: number,
	RepCount: number,
	-- When the marker last started from the left, in workspace:GetServerTimeNow().
	StartedAt: number,
	WasGood: boolean?,
	Position: Vector3,
}

local Module = {}

Module.RepCount = 5
Module.Distance = 12
-- How much of the bar counts.
Module.Zone = 0.24
-- From one side to the other. Every good lift makes the next one quicker.
Module.SweepSeconds = { 1.4, 1.25, 1.1, 0.95, 0.85 }

-- From 0 on the left to 1 on the right.
function Module.getMarker(reps: number, elapsed: number): number
	local sweep = (elapsed / Module.SweepSeconds[math.min(reps + 1, Module.RepCount)]) % 2
	return if sweep > 1 then 2 - sweep else sweep
end

function Module.isGood(reps: number, elapsed: number): boolean
	return math.abs(Module.getMarker(reps, elapsed) - 0.5) <= Module.Zone / 2
end

return Module

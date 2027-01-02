--!strict

-- Gather: waiting for the leader to start. Pattern: repeating shapes. Banks go on with
-- Switch: everyone uses a different switch together, and Grab: taking what the vault holds.
export type Step = "Gather" | "Pattern" | "Switch" | "Grab"

-- What each player in a robbery sees. Shapes are numbers from 1 to ShapeCount, and times
-- are in workspace:GetServerTimeNow().
export type View = {
	Name: string,
	Position: Vector3,
	-- What each player gets for all of it.
	Reward: number,
	Difficulty: string?,
	Step: Step,
	-- The first one leads.
	Crew: { { Name: string, UserId: number } },
	MinCrew: number,
	MaxCrew: number,
	-- What each player has so far.
	Take: number,
	Round: number,
	RoundCount: number,
	Pattern: { number },
	-- How much of the pattern has been repeated.
	Typed: number,
	-- The pattern hides, and presses count, from here on.
	HiddenAt: number,
	EndsAt: number,
	-- Switches used, or loot taken.
	Done: number,
	Needed: number,
}

local Module = { ShapeCount = 4, Distance = 18 }

-- Who in the crew presses this shape of the pattern. Each pattern starts with someone else.
function Module.getTurn(index: number, round: number, crewSize: number): number
	return (index + round - 2) % crewSize + 1
end

return Module

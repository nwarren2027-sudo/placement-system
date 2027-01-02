--!strict

-- What each player in a robbery sees. Shapes are numbers from 1 to ShapeCount, and times
-- are in workspace:GetServerTimeNow().
export type View = {
	Name: string,
	Position: Vector3,
	-- What each player gets for every pattern.
	Reward: number,
	-- The first one leads.
	Crew: { { Name: string, UserId: number } },
	MinCrew: number,
	MaxCrew: number,
	-- What the finished patterns are worth to each player.
	Take: number,
	-- 0 while the crew gathers.
	Round: number,
	RoundCount: number,
	Pattern: { number },
	-- How much of the pattern has been repeated.
	Typed: number,
	-- The pattern hides, and presses count, from here on.
	HiddenAt: number,
	EndsAt: number,
}

local Module = { ShapeCount = 4, Distance = 18 }

-- Who in the crew presses this shape of the pattern. Each pattern starts with someone else.
function Module.getTurn(index: number, round: number, crewSize: number): number
	return (index + round - 2) % crewSize + 1
end

return Module

--!strict

-- What the player sees. Shapes are numbers from 1 to ShapeCount, and times are in
-- workspace:GetServerTimeNow().
export type View = {
	Name: string,
	Position: Vector3,
	Reward: number,
	-- What the finished patterns are worth.
	Take: number,
	Round: number,
	RoundCount: number,
	Pattern: { number },
	-- The pattern hides, and answers count, from here on.
	HiddenAt: number,
	EndsAt: number,
}

return { ShapeCount = 4, Distance = 18 }

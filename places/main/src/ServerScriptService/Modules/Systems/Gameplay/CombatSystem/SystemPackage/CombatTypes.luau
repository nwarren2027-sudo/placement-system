--!strict

export type Attack = {
	Damage: number,
	-- From one swing to the next.
	Seconds: number,
	-- From the start of a swing to when it lands.
	Windup: number,
	-- Between the middles of two characters.
	Reach: number,
	-- How wide in front of the attacker it lands, in degrees.
	Arc: number,
	Style: "Punch" | "Swing" | "Shoot",
	-- Which of the client's sounds it makes.
	Sound: string,
	-- The color of its shot, for an attack that is aimed from a distance.
	Beam: Color3?,
}

return {}

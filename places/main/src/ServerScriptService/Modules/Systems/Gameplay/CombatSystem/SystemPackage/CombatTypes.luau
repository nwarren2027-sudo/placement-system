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
}

return {}

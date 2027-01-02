--!strict

type Contact = {
	Name: string,
	Area: string,
	-- What they sell. They buy everything else.
	Sells: { string },
	Bonus: number?,
	-- Where they stand, on the ground, and the way they look.
	Position: Vector3,
	Facing: Vector3,
	Look: number,
	Order: number,
}

local Module = {}

Module.Goods = {
	GhostPaint = { Price = 120, Limit = 12 },
	StormJar = { Price = 260, Limit = 8 },
	FallenSatellite = { Price = 500, Limit = 5 },
	MoonGold = { Price = 1100, Limit = 3 },
}
Module.Contacts = {
	Patch = {
		Name = "Patch",
		Area = "Southside",
		Sells = { "GhostPaint" },
		Position = Vector3.new(-2943, 11.6, -499),
		Facing = Vector3.new(-1, 0, 0),
		Look = 1,
		Order = 1,
	},
	Gauge = {
		Name = "Gauge",
		Area = "Industrial District",
		Sells = { "StormJar" },
		Position = Vector3.new(-2176, 9.25, 2013),
		Facing = Vector3.new(1, 0, 0),
		Look = 2,
		Order = 2,
	},
	Nightjar = {
		Name = "Nightjar",
		Area = "Port",
		Sells = { "FallenSatellite" },
		Position = Vector3.new(-1466, 10, 3324),
		Facing = Vector3.new(0, 0, 1),
		Look = 3,
		Order = 3,
	},
	-- Only a boat gets there, so the prices are better.
	Brine = {
		Name = "Old Brine",
		Area = "Remote Island, by boat",
		Sells = { "MoonGold" },
		Bonus = 0.15,
		Position = Vector3.new(707.5, 4.1, 2853),
		Facing = Vector3.new(1, 0, 0),
		Look = 4,
		Order = 4,
	},
} :: { [string]: Contact }
Module.Stashes = {
	{ GhostPaint = 6, StormJar = 4 },
	{ StormJar = 3, FallenSatellite = 2 },
	{ FallenSatellite = 2, MoonGold = 1 },
} :: { { [string]: number } }

return Module

--!strict

local Module = {}

Module.LostParcels = {
	Seconds = 300,
	Count = 8,
	-- If fewer fit on a street, another street is tried.
	MinCount = 5,
	-- All of them together pay about as much as a run of work.
	Reward = 220,
	Gap = 48,
	-- From the middle of a street to its sidewalk, by the street's width on the map.
	StreetWidth = 36,
	Sidewalk = 22.8,
	Model = "BoxSmall",
	Scale = 1.5,
}

Module.BusyJob = {
	Seconds = 360,
	-- Added to the pay of every run.
	Bonus = 0.25,
}

Module.BeachParty = {
	Seconds = 330,
	-- Late enough for the lights and fireworks.
	Hours = { Opens = 17, Closes = 2 },
	Place = "Solmare Beach",
	Spot = Vector3.new(2420, 60, -300),
	-- Both are in Roblox's free APM Music library.
	Music = { "rbxassetid://1837779005", "rbxassetid://1846786517" },
	MusicVolume = 0.5,
	MusicDistance = 420,
	-- From the spot, as x, z, and degrees.
	Props = {
		{ Name = "Jukebox", X = 0, Z = 0, Turn = 90 },
		{ Name = "TikiBar", X = 12, Z = -26, Turn = 45 },
		{ Name = "PicnicTable", X = -6, Z = 24, Turn = 20 },
		{ Name = "PicnicTable", X = 8, Z = 30, Turn = -15 },
		{ Name = "BeachUmbrella", X = -20, Z = 22, Turn = 0 },
		{ Name = "BeachUmbrella", X = 22, Z = 12, Turn = 40 },
		{ Name = "BeachUmbrella", X = -22, Z = -18, Turn = 80 },
	},
	-- Free, on and around the picnic tables.
	Snacks = {
		{ Item = "Watermelon", X = -12, Z = 20 },
		{ Item = "Cola", X = -10, Z = 29 },
		{ Item = "CakeSlice", X = 2, Z = 32 },
		{ Item = "Burger", X = 4, Z = 25 },
		{ Item = "Cola", X = 14, Z = 26 },
		{ Item = "Watermelon", X = 13, Z = 33 },
	},
	Lights = {
		Color3.fromRGB(255, 90, 170),
		Color3.fromRGB(70, 220, 210),
		Color3.fromRGB(255, 190, 80),
	},
	Dancers = 12,
	DancerLooks = { "Surfer", "Swimmer", "Sunbather", "Skater", "Student", "Shopper" },
	-- Only devices this close draw the dancers and the fireworks.
	ViewDistance = 260,
	FireworkDistance = 1400,
	FireworkSound = "rbxassetid://9114447096",
}

return Module

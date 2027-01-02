--!strict

-- Who and what fills the city's streets. Counts are for a computer; phones get the share in
-- TouchShare.

type Look = { Body: "Man" | "Woman", Wear: { [string]: string } }
export type Area = {
	-- How many people walk near the player, and how many cars drive there.
	Walkers: { Day: number, Night: number },
	Cars: { Day: number, Night: number },
	-- The share of benches, chairs, and loungers with someone on them.
	Seats: { Day: number, Night: number },
	Looks: { string },
	Vehicles: { string },
}

local Module = {}

Module.SeatTag, Module.SignalTag = "CitySeat", "TrafficSignal"
Module.VehicleFolder = "CityTraffic"
Module.CollisionGroup = "Citizens"
Module.TouchShare = 0.5
-- The share of them who stay out in bad weather.
Module.WeatherShares = { Rain = 0.5, Storm = 0.25 } :: { [string]: number? }

-- Single meshes of MapTools.Props, so a car in traffic is one part.
Module.Vehicles =
	{ "Sedan", "CarMedium", "CarSmall", "MuscleCar", "Van", "Taxi", "Ambulance", "SemiTruck" }

-- Roblox's own bodies, skin tones, and animations.
Module.Bodies = {
	Man = {
		Torso = 86500008,
		RightArm = 86500036,
		LeftArm = 86500054,
		LeftLeg = 86500064,
		RightLeg = 86500078,
	},
	Woman = {
		Torso = 86499666,
		RightArm = 86499698,
		LeftArm = 86499716,
		LeftLeg = 86499753,
		RightLeg = 86499793,
	},
} :: { [string]: { [string]: number } }
Module.Skins = {
	Color3.fromRGB(234, 184, 146),
	Color3.fromRGB(204, 142, 105),
	Color3.fromRGB(160, 110, 80),
	Color3.fromRGB(124, 92, 70),
	Color3.fromRGB(86, 66, 54),
}
Module.Animations = {
	Idle = "rbxassetid://507766388",
	Walk = "rbxassetid://507777826",
	Sit = "rbxassetid://2506281703",
	Wave = "rbxassetid://507770239",
	Dance = "rbxassetid://507771019",
	Cheer = "rbxassetid://507770677",
}

-- Everything they wear is from CosmeticCatalog, so players can buy what they see.
Module.Looks = {
	Banker = {
		Body = "Man",
		Wear = {
			Hair = "SidePartBlack",
			Top = "KnitBlack",
			Jacket = "CoatStriped",
			Bottom = "SweatsBlack",
			Shoes = "SneakersGray",
		},
	},
	Broker = {
		Body = "Woman",
		Wear = {
			Hair = "BangsBlack",
			Top = "KnitBeige",
			Jacket = "TrenchWhite",
			Bottom = "SweatsNavy",
			Shoes = "CanvasGray",
		},
	},
	Lawyer = {
		Body = "Woman",
		Wear = {
			Hair = "PonytailRed",
			Top = "KnitGray",
			Jacket = "CoatSalmon",
			Bottom = "SweatsBlack",
			Shoes = "CanvasWhite",
		},
	},
	Commuter = {
		Body = "Man",
		Wear = {
			Hair = "CurlyFadeBlack",
			Top = "KnitGray",
			Bottom = "CargoBlack",
			Shoes = "SneakersGray",
			Face = "Aviators",
		},
	},
	Shopper = {
		Body = "Woman",
		Wear = {
			Hair = "WavesBrown",
			Top = "BaseballRed",
			Jacket = "DenimLight",
			Bottom = "SweatsNavy",
			Shoes = "SneakersWhite",
		},
	},
	Student = {
		Body = "Man",
		Wear = {
			Hair = "AfroBlack",
			Top = "StripedWhite",
			Jacket = "HoodieTeal",
			Bottom = "SweatsGray",
			Shoes = "CanvasTeal",
		},
	},
	Skater = {
		Body = "Man",
		Wear = {
			Hair = "DreadsBlack",
			Top = "TeeCoral",
			Bottom = "CargoBrown",
			Shoes = "SneakersSun",
		},
	},
	Neighbor = {
		Body = "Woman",
		Wear = {
			Hair = "BraidsBlack",
			Top = "StripedBlack",
			Jacket = "DenimPink",
			Bottom = "SweatsGray",
			Shoes = "CanvasWhite",
		},
	},
	Worker = {
		Body = "Man",
		Wear = {
			Hair = "ShortCurlsBlack",
			Top = "TeeGray",
			Jacket = "HoodieOrange",
			Bottom = "CargoBrown",
			Shoes = "SneakersGray",
		},
	},
	Docker = {
		Body = "Man",
		Wear = {
			Hair = "SleekBrown",
			Top = "TeeGray",
			Jacket = "ParkaBrown",
			Bottom = "CargoBlack",
			Shoes = "SneakersGray",
		},
	},
	Surfer = {
		Body = "Man",
		Wear = {
			Hair = "SurferBlonde",
			Top = "TeeTeal",
			Bottom = "TrunksWhite",
			Shoes = "CanvasWhite",
			Neck = "ShellNecklace",
		},
	},
	Swimmer = {
		Body = "Woman",
		Wear = {
			Hair = "PonytailBlack",
			Top = "TeeSun",
			Bottom = "TrunksBlue",
			Shoes = "CanvasCoral",
			Face = "ShadesOrange",
		},
	},
	Sunbather = {
		Body = "Woman",
		Wear = {
			Hair = "WavesBlonde",
			Top = "TeeCoral",
			Bottom = "Bermudas",
			Shoes = "CanvasTeal",
		},
	},
	Clerk = {
		Body = "Woman",
		Wear = {
			Hair = "BangsBlack",
			Top = "TeeTeal",
			Bottom = "SweatsNavy",
			Shoes = "CanvasWhite",
		},
	},
	Cashier = {
		Body = "Man",
		Wear = {
			Hair = "SidePartBrown",
			Top = "TeeTeal",
			Bottom = "SweatsBlack",
			Shoes = "CanvasWhite",
		},
	},
} :: { [string]: Look }

const CITY_CARS = { "Sedan", "Sedan", "CarMedium", "CarSmall", "MuscleCar", "Van", "Taxi" }

-- By the names the map shows. Elsewhere is for the islands.
Module.Areas = {
	["Financial District"] = {
		Walkers = { Day = 18, Night = 5 },
		Cars = { Day = 12, Night = 5 },
		Seats = { Day = 0.3, Night = 0.05 },
		Looks = { "Banker", "Broker", "Lawyer", "Commuter", "Shopper" },
		Vehicles = { "Sedan", "CarMedium", "Taxi", "Taxi", "MuscleCar", "Van", "Ambulance" },
	},
	["Commercial District"] = {
		Walkers = { Day = 18, Night = 12 },
		Cars = { Day = 12, Night = 8 },
		Seats = { Day = 0.35, Night = 0.2 },
		Looks = { "Shopper", "Student", "Skater", "Neighbor", "Commuter", "Swimmer" },
		Vehicles = CITY_CARS,
	},
	["Residential Suburbs"] = {
		Walkers = { Day = 7, Night = 2 },
		Cars = { Day = 6, Night = 2 },
		Seats = { Day = 0.12, Night = 0 },
		Looks = { "Neighbor", "Student", "Shopper", "Commuter" },
		Vehicles = { "Sedan", "CarMedium", "CarSmall", "Van" },
	},
	["Southside"] = {
		Walkers = { Day = 14, Night = 8 },
		Cars = { Day = 9, Night = 5 },
		Seats = { Day = 0.25, Night = 0.1 },
		Looks = { "Skater", "Neighbor", "Student", "Worker", "Shopper" },
		Vehicles = CITY_CARS,
	},
	["Industrial District & Port"] = {
		Walkers = { Day = 8, Night = 2 },
		Cars = { Day = 9, Night = 4 },
		Seats = { Day = 0.15, Night = 0 },
		Looks = { "Worker", "Docker", "Worker", "Commuter" },
		Vehicles = { "SemiTruck", "Van", "Van", "Sedan", "CarMedium" },
	},
	["Marina District"] = {
		Walkers = { Day = 12, Night = 6 },
		Cars = { Day = 8, Night = 4 },
		Seats = { Day = 0.3, Night = 0.1 },
		Looks = { "Surfer", "Swimmer", "Lawyer", "Shopper", "Sunbather" },
		Vehicles = CITY_CARS,
	},
	["Solmare Beach"] = {
		Walkers = { Day = 18, Night = 12 },
		Cars = { Day = 9, Night = 7 },
		Seats = { Day = 0.4, Night = 0.08 },
		Looks = { "Surfer", "Swimmer", "Sunbather", "Skater", "Student" },
		Vehicles = CITY_CARS,
	},
	Elsewhere = {
		Walkers = { Day = 5, Night = 1 },
		Cars = { Day = 0, Night = 0 },
		Seats = { Day = 0.25, Night = 0.03 },
		Looks = { "Surfer", "Swimmer", "Sunbather" },
		Vehicles = CITY_CARS,
	},
	-- Nobody strolls around in there.
	["Prison Island"] = {
		Walkers = { Day = 0, Night = 0 },
		Cars = { Day = 0, Night = 0 },
		Seats = { Day = 0, Night = 0 },
		Looks = { "Commuter" },
		Vehicles = CITY_CARS,
	},
} :: { [string]: Area }

-- From the middle of a street, by its width on the map: where people walk, and where the
-- middle of the lane is that traffic uses.
Module.Sidewalks = { [36] = 22.8, [56] = 34.8 } :: { [number]: number? }
Module.Lanes = { [36] = 5.5, [56] = 10 } :: { [number]: number? }
Module.Speeds = { [36] = 24, [56] = 34 } :: { [number]: number }

-- Where the hips of someone sitting are, from the seat's pivot.
Module.Seats = {
	Bench = CFrame.new(0, 3.5, 0),
	WoodBench = CFrame.new(0, 3.5, 0),
	CafeChair = CFrame.new(0, 3.5, 0),
	-- On its edge, with the feet in the sand.
	Lounger = CFrame.new(0, 4.1, -1.1),
} :: { [string]: CFrame? }

Module.Clerks = { "Clerk", "Cashier" }
Module.Greetings = { "Hi there!", "Welcome in!", "Good to see you!", "Need a hand?" }

return Module

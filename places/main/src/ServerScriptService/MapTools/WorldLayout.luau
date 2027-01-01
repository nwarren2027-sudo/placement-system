--!strict

--[[
	The Solmare Bay world plan. Units are studs, +X is east, and +Z is south.
	Points are Vector2.new(x, z). Sea level is Y = 0.
]]

export type Landmass = {
	Name: string,
	Material: Enum.Material,
	Outline: { Vector2 },
	SandWidth: number,
}
export type Buildings = {
	Footprint: Vector2,
	Gap: number,
	MinHeight: number,
	MaxHeight: number,
}
export type Zone = { Center: Vector2, Radius: number }
export type Hill = { Center: Vector2, Radius: number, Height: number }
-- Water cut through the land or the seabed. Floor is its deepest height.
export type Channel = { Points: { Vector2 }, Width: number, Bank: number, Floor: number }
export type District = {
	Name: string,
	Label: string,
	Zones: { Zone },
	Color: Color3,
	Paving: number,
	StreetSpacing: number,
	HasStreetParking: boolean,
	Buildings: Buildings,
}
export type RouteClass = "Highway" | "Arterial" | "Bridge" | "BoatRoute"
export type BridgeDesign = {
	Style: "CableStayed" | "Arch" | "Truss",
	RoadWidth: number,
	WalkWidth: number,
	-- Set when the road at the far end is narrower than the bridge.
	EndRoadWidth: number?,
	DeckY: number,
	RampLength: number,
	MainSpan: number,
	-- What the signs name for traffic entering at the first and last point.
	StartSign: string,
	EndSign: string,
}
export type Route = {
	Name: string,
	Class: RouteClass,
	Points: { Vector2 },
	Bridge: BridgeDesign?,
}
export type NeighborhoodStreet = {
	Name: string,
	Neighborhood: string,
	Points: { Vector2 },
	IsDeadEnd: boolean?,
	HasParking: boolean?,
}
export type Landmark = {
	Place: string,
	Name: string,
	Position: Vector2,
	Size: Vector3,
	Color: Color3,
}
export type Dock = {
	Name: string,
	Position: Vector2,
	Size: Vector2,
}
export type PlaceLabel = {
	Text: string,
	Position: Vector2,
	Height: number,
}

const ISLAND_POINTS = 24

local function ellipse(centerX: number, centerZ: number, radiusX: number, radiusZ: number)
	local points = {}
	for index = 1, ISLAND_POINTS do
		local angle = index / ISLAND_POINTS * 2 * math.pi
		-- The two sine terms keep the islands from being perfect ovals.
		local wobble = 1 + 0.06 * math.sin(angle * 3 + centerX) + 0.04 * math.sin(angle * 5)
		table.insert(
			points,
			Vector2.new(
				centerX + math.cos(angle) * radiusX * wobble,
				centerZ + math.sin(angle) * radiusZ * wobble
			)
		)
	end
	return points
end

local Module = {}

Module.OceanHalfExtent = 4608
-- Water continues past the boundary walls so no edge shows from inside them.
Module.HorizonHalfExtent = 7680
Module.SeabedY = -38
Module.LandY = 10

Module.RouteWidths = {
	Highway = 80,
	Arterial = 56,
	BoatRoute = 10,
} :: { [RouteClass]: number }

-- Curb to curb. A highway has six 12-stud lanes, an arterial four 12-stud lanes
-- and a median, and a local street two 10-stud lanes and parking on both sides.
Module.RoadWidths = { Highway = 80, Arterial = 56, Local = 36, Ramp = 22 }
Module.SidewalkWidths = { Highway = 0, Arterial = 10, Local = 7, Ramp = 0 }
Module.MedianWidth = 8
Module.HighwayDeckY = 33

Module.Landmasses = {
	{
		Name = "Mainland",
		Material = Enum.Material.Grass,
		SandWidth = 55,
		Outline = {
			Vector2.new(-3980, -2500),
			Vector2.new(-3960, -2950),
			Vector2.new(-3780, -3260),
			Vector2.new(-3420, -3480),
			Vector2.new(-2900, -3520),
			Vector2.new(-2400, -3400),
			Vector2.new(-1950, -3500),
			Vector2.new(-1500, -3450),
			Vector2.new(-850, -3000),
			Vector2.new(-420, -2350),
			Vector2.new(-250, -1700),
			Vector2.new(-320, -900),
			Vector2.new(-750, -350),
			Vector2.new(-900, 100),
			Vector2.new(-700, 450),
			Vector2.new(-280, 700),
			Vector2.new(-200, 1100),
			Vector2.new(-350, 1700),
			Vector2.new(-150, 2100),
			Vector2.new(-150, 3000),
			Vector2.new(-600, 3500),
			Vector2.new(-2300, 3500),
			Vector2.new(-2700, 2000),
			Vector2.new(-3820, 1450),
			Vector2.new(-3990, 900),
			Vector2.new(-3880, 200),
			Vector2.new(-4010, -600),
			Vector2.new(-3870, -1500),
		},
	},
	{
		Name = "SolmareBeach",
		Material = Enum.Material.Sand,
		SandWidth = 60,
		Outline = {
			Vector2.new(1650, -2450),
			Vector2.new(2250, -2500),
			Vector2.new(2520, -1900),
			Vector2.new(2580, 0),
			Vector2.new(2480, 1900),
			Vector2.new(2200, 2600),
			Vector2.new(1750, 2500),
			Vector2.new(1470, 1900),
			Vector2.new(1540, 900),
			Vector2.new(1430, 0),
			Vector2.new(1480, -1500),
		},
	},
	{
		Name = "PrisonIsland",
		Material = Enum.Material.Rock,
		SandWidth = 0,
		Outline = ellipse(2900, -3500, 500, 380),
	},
	{
		Name = "LuxuryIsland",
		Material = Enum.Material.Grass,
		SandWidth = 40,
		Outline = ellipse(99, -3650, 340, 260),
	},
	{
		Name = "ResortIsland",
		Material = Enum.Material.Sand,
		SandWidth = 90,
		Outline = ellipse(1040, -2700, 300, 240),
	},
	{
		Name = "FishingIsland",
		Material = Enum.Material.Grass,
		SandWidth = 35,
		Outline = ellipse(60, -100, 260, 220),
	},
	{
		Name = "MangroveIsland",
		Material = Enum.Material.LeafyGrass,
		SandWidth = 0,
		Outline = ellipse(900, -200, 310, 360),
	},
	{
		Name = "RemoteIsland",
		Material = Enum.Material.Ground,
		SandWidth = 35,
		Outline = ellipse(700, 3100, 420, 300),
	},
} :: { Landmass }

Module.Districts = {
	{
		Name = "FinancialDistrict",
		Label = "Financial District",
		Zones = {
			{ Center = Vector2.new(-1150, -1400), Radius = 620 },
		},
		Color = Color3.fromRGB(80, 130, 200),
		Paving = 1,
		StreetSpacing = 290,
		HasStreetParking = true,
		Buildings = {
			Footprint = Vector2.new(96, 88),
			Gap = 14,
			MinHeight = 90,
			MaxHeight = 470,
		},
	},
	{
		Name = "CommercialDistrict",
		Label = "Commercial District",
		Zones = {
			{ Center = Vector2.new(-1650, 0), Radius = 660 },
		},
		Color = Color3.fromRGB(235, 160, 60),
		Paving = 0.9,
		StreetSpacing = 280,
		HasStreetParking = true,
		Buildings = {
			Footprint = Vector2.new(98, 82),
			Gap = 12,
			MinHeight = 28,
			MaxHeight = 90,
		},
	},
	{
		Name = "ResidentialSuburbs",
		Label = "Residential Suburbs",
		Zones = {
			{ Center = Vector2.new(-2900, -2300), Radius = 1000 },
			{ Center = Vector2.new(-1500, -2750), Radius = 480 },
		},
		Color = Color3.fromRGB(110, 180, 90),
		Paving = 0.04,
		StreetSpacing = 300,
		HasStreetParking = false,
		Buildings = {
			Footprint = Vector2.new(52, 44),
			Gap = 30,
			MinHeight = 16,
			MaxHeight = 30,
		},
	},
	{
		Name = "Southside",
		Label = "Southside",
		Zones = {
			{ Center = Vector2.new(-3000, -150), Radius = 800 },
			{ Center = Vector2.new(-2850, 750), Radius = 420 },
			{ Center = Vector2.new(-2650, 1150), Radius = 340 },
		},
		Color = Color3.fromRGB(180, 90, 80),
		Paving = 0.62,
		StreetSpacing = 270,
		HasStreetParking = true,
		Buildings = {
			Footprint = Vector2.new(82, 62),
			Gap = 14,
			MinHeight = 26,
			MaxHeight = 72,
		},
	},
	{
		Name = "IndustrialDistrict",
		Label = "Industrial District & Port",
		Zones = {
			{ Center = Vector2.new(-1350, 2450), Radius = 900 },
			{ Center = Vector2.new(-2200, 1750), Radius = 380 },
		},
		Color = Color3.fromRGB(140, 140, 150),
		Paving = 0.95,
		StreetSpacing = 360,
		HasStreetParking = false,
		Buildings = {
			Footprint = Vector2.new(165, 115),
			Gap = 30,
			MinHeight = 34,
			MaxHeight = 60,
		},
	},
	{
		Name = "MarinaDistrict",
		Label = "Marina District",
		Zones = {
			{ Center = Vector2.new(-950, 1100), Radius = 520 },
		},
		Color = Color3.fromRGB(70, 190, 190),
		Paving = 0.8,
		StreetSpacing = 280,
		HasStreetParking = true,
		Buildings = {
			Footprint = Vector2.new(86, 74),
			Gap = 18,
			MinHeight = 36,
			MaxHeight = 150,
		},
	},
} :: { District }

-- Kept apart because its zone must not reach across the bay to the mainland.
Module.BeachDistrict = {
	Name = "SolmareBeach",
	Label = "Solmare Beach",
	Zones = {
		{ Center = Vector2.new(1950, 0), Radius = 2200 },
	},
	Color = Color3.fromRGB(240, 150, 180),
	Paving = 0.9,
	StreetSpacing = 1000,
	HasStreetParking = false,
	Buildings = {
		Footprint = Vector2.new(84, 74),
		Gap = 14,
		MinHeight = 34,
		MaxHeight = 150,
	},
} :: District

Module.Hills = {
	{ Center = Vector2.new(-3350, -2850), Radius = 620, Height = 190 },
	{ Center = Vector2.new(-2500, -2850), Radius = 460, Height = 110 },
	{ Center = Vector2.new(-3150, -1450), Radius = 380, Height = 60 },
	{ Center = Vector2.new(99, -3670), Radius = 225, Height = 34 },
	{ Center = Vector2.new(640, 3150), Radius = 300, Height = 48 },
	{ Center = Vector2.new(20, -160), Radius = 180, Height = 16 },
	{ Center = Vector2.new(2900, -3500), Radius = 900, Height = 14 },
	-- Below sea level, so these two fill with water.
	{ Center = Vector2.new(-2330, -1720), Radius = 170, Height = -34 },
	{ Center = Vector2.new(-2250, 1850), Radius = 190, Height = -34 },
} :: { Hill }

Module.Marshes = {
	{ Center = Vector2.new(-3300, 1400), Radius = 640 },
	{ Center = Vector2.new(900, -200), Radius = 480 },
} :: { Zone }

Module.Channels = {
	-- The boat trail through Mangrove Island.
	{
		Points = {
			Vector2.new(540, -110),
			Vector2.new(690, -165),
			Vector2.new(800, -290),
			Vector2.new(930, -335),
			Vector2.new(1050, -260),
			Vector2.new(1055, -110),
			Vector2.new(1120, 10),
			Vector2.new(1240, 50),
		},
		Width = 34,
		Bank = 26,
		Floor = -9,
	},
	{
		Points = { Vector2.new(930, -335), Vector2.new(1010, -470), Vector2.new(1030, -620) },
		Width = 26,
		Bank = 24,
		Floor = -8,
	},
	-- Gull Harbor's basin.
	{
		Points = { Vector2.new(-70, 176), Vector2.new(60, 184), Vector2.new(190, 168) },
		Width = 120,
		Bank = 34,
		Floor = -13,
	},
} :: { Channel }

-- Shores with a vertical quay or promenade in place of a beach.
Module.Seawalls = {
	{ Center = Vector2.new(-150, 2550), Radius = 620 },
	{ Center = Vector2.new(-280, -1350), Radius = 520 },
	{ Center = Vector2.new(-230, 1080), Radius = 330 },
} :: { Zone }

Module.Routes = {
	{
		Name = "BayExpressway",
		Class = "Highway",
		Points = {
			Vector2.new(-1875, -2825),
			Vector2.new(-1850, -2500),
			Vector2.new(-1950, -1700),
			Vector2.new(-2150, -1100),
			Vector2.new(-2350, -400),
			Vector2.new(-2300, 400),
			Vector2.new(-2350, 1000),
			Vector2.new(-2050, 1500),
			Vector2.new(-1500, 1660),
			Vector2.new(-900, 1650),
			Vector2.new(-500, 1650),
		},
	},
	{
		Name = "FinancialAvenue",
		Class = "Arterial",
		Points = {
			Vector2.new(-2675, -1250),
			Vector2.new(-2400, -1380),
			Vector2.new(-2050, -1400),
			Vector2.new(-1600, -1420),
			Vector2.new(-1000, -1350),
			Vector2.new(-450, -1350),
		},
	},
	{
		Name = "BayfrontNorth",
		Class = "Arterial",
		Points = {
			Vector2.new(-725, -1350),
			Vector2.new(-650, -1800),
			Vector2.new(-900, -2400),
			Vector2.new(-1400, -2850),
			Vector2.new(-1875, -2825),
		},
	},
	{
		Name = "BayfrontDrive",
		Class = "Arterial",
		Points = {
			Vector2.new(-725, -1350),
			Vector2.new(-600, -1000),
			Vector2.new(-900, -450),
			Vector2.new(-1040, 100),
			Vector2.new(-950, 500),
			Vector2.new(-600, 800),
			Vector2.new(-450, 1150),
			Vector2.new(-600, 1450),
			Vector2.new(-700, 1750),
			Vector2.new(-600, 2200),
			Vector2.new(-750, 2700),
			Vector2.new(-1125, 2825),
		},
	},
	{
		Name = "TowerStreet",
		Class = "Arterial",
		Points = {
			Vector2.new(-1150, -2625),
			Vector2.new(-1250, -2100),
			Vector2.new(-1300, -1385),
			Vector2.new(-1350, -1000),
			Vector2.new(-1425, -690),
		},
	},
	{
		Name = "CrosstownNorth",
		Class = "Arterial",
		Points = {
			Vector2.new(-2725, -600),
			Vector2.new(-2500, -740),
			Vector2.new(-2250, -750),
			Vector2.new(-1700, -620),
			Vector2.new(-1150, -760),
			Vector2.new(-750, -725),
		},
	},
	{
		Name = "MarketStreet",
		Class = "Arterial",
		Points = {
			Vector2.new(-1425, -690),
			Vector2.new(-1480, -200),
			Vector2.new(-1380, 250),
			Vector2.new(-1600, 750),
		},
	},
	{
		Name = "PortRoad",
		Class = "Arterial",
		Points = {
			Vector2.new(-1600, 750),
			Vector2.new(-1400, 1000),
			Vector2.new(-1200, 1300),
			Vector2.new(-1200, 1655),
			Vector2.new(-1200, 2100),
			Vector2.new(-1000, 2600),
			Vector2.new(-1250, 3050),
			Vector2.new(-1700, 2950),
			Vector2.new(-1900, 2400),
			Vector2.new(-1775, 1580),
			Vector2.new(-1900, 1150),
			Vector2.new(-2087, 740),
		},
	},
	{
		Name = "SuburbParkway",
		Class = "Arterial",
		Points = {
			Vector2.new(-1200, -2362),
			Vector2.new(-1550, -2200),
			Vector2.new(-1900, -2100),
			Vector2.new(-2300, -2050),
			Vector2.new(-2900, -2300),
			Vector2.new(-3350, -2200),
			Vector2.new(-3600, -1700),
			Vector2.new(-3500, -1000),
			Vector2.new(-3450, -400),
			Vector2.new(-3300, 0),
			Vector2.new(-2900, 30),
			Vector2.new(-2325, 0),
			Vector2.new(-2150, -150),
			Vector2.new(-1800, -330),
			Vector2.new(-1452, -445),
		},
	},
	{
		Name = "WestAvenue",
		Class = "Arterial",
		Points = {
			Vector2.new(-2600, -2175),
			Vector2.new(-2700, -1600),
			Vector2.new(-2650, -900),
			Vector2.new(-2800, -300),
			Vector2.new(-2800, 300),
			Vector2.new(-2600, 800),
			Vector2.new(-2325, 700),
			Vector2.new(-1850, 780),
			Vector2.new(-1350, 720),
			Vector2.new(-775, 650),
		},
	},
	{
		Name = "OceanBoulevard",
		Class = "Arterial",
		Points = {
			Vector2.new(1950, -2250),
			Vector2.new(2170, -2200),
			Vector2.new(2230, -1900),
			Vector2.new(2260, -900),
			Vector2.new(2280, 0),
			Vector2.new(2240, 1000),
			Vector2.new(2170, 1900),
			Vector2.new(2120, 2200),
			Vector2.new(1920, 2250),
		},
	},
	{
		Name = "BaysideRoad",
		Class = "Arterial",
		Points = {
			Vector2.new(1950, -2250),
			Vector2.new(1730, -2200),
			Vector2.new(1690, -1900),
			Vector2.new(1660, -900),
			Vector2.new(1610, 0),
			Vector2.new(1690, 1000),
			Vector2.new(1670, 1900),
			Vector2.new(1720, 2200),
			Vector2.new(1920, 2250),
		},
	},
	{
		Name = "BeachNorthLink",
		Class = "Arterial",
		Points = {
			Vector2.new(1620, -1350),
			Vector2.new(2245, -1350),
		},
	},
	{
		Name = "BeachMidLink",
		Class = "Arterial",
		Points = {
			Vector2.new(1640, -450),
			Vector2.new(2270, -450),
		},
	},
	{
		Name = "BeachPlazaLink",
		Class = "Arterial",
		Points = {
			Vector2.new(1650, 600),
			Vector2.new(2255, 600),
		},
	},
	{
		Name = "BeachSouthLink",
		Class = "Arterial",
		Points = {
			Vector2.new(1620, 1650),
			Vector2.new(2190, 1650),
		},
	},
	{
		Name = "NorthCauseway",
		Class = "Bridge",
		Points = {
			Vector2.new(-450, -1350),
			Vector2.new(1620, -1350),
		},
		Bridge = {
			Style = "CableStayed",
			RoadWidth = 56,
			WalkWidth = 10,
			DeckY = 54,
			RampLength = 600,
			MainSpan = 516,
			StartSign = "Solmare Beach",
			EndSign = "Downtown",
		},
	},
	{
		Name = "SouthCauseway",
		Class = "Bridge",
		Points = {
			Vector2.new(-500, 1650),
			Vector2.new(1620, 1650),
		},
		Bridge = {
			Style = "Arch",
			RoadWidth = 80,
			WalkWidth = 0,
			EndRoadWidth = 56,
			DeckY = 54,
			RampLength = 600,
			MainSpan = 480,
			StartSign = "Solmare Beach",
			EndSign = "Bay Expressway",
		},
	},
	{
		Name = "PrisonBridge",
		Class = "Bridge",
		Points = {
			Vector2.new(1950, -2250),
			Vector2.new(2680, -3290),
		},
		Bridge = {
			Style = "Truss",
			RoadWidth = 36,
			WalkWidth = 7,
			DeckY = 40,
			RampLength = 460,
			MainSpan = 288,
			StartSign = "Prison Island",
			EndSign = "Solmare Beach",
		},
	},
	{
		Name = "LuxuryIslandRoute",
		Class = "BoatRoute",
		Points = { Vector2.new(-130, -1700), Vector2.new(99, -3250) },
	},
	{
		Name = "ResortIslandRoute",
		Class = "BoatRoute",
		Points = { Vector2.new(-130, -1700), Vector2.new(1040, -2330) },
	},
	{
		Name = "FishingIslandRoute",
		Class = "BoatRoute",
		Points = { Vector2.new(-85, 1116), Vector2.new(170, 1116), Vector2.new(60, 250) },
	},
	{
		Name = "MangroveIslandRoute",
		Class = "BoatRoute",
		Points = { Vector2.new(-85, 1116), Vector2.new(170, 1116), Vector2.new(900, 290) },
	},
	{
		Name = "RemoteIslandRoute",
		Class = "BoatRoute",
		-- Passes under the main arch of the South Causeway.
		Points = {
			Vector2.new(-85, 1116),
			Vector2.new(170, 1116),
			Vector2.new(560, 1480),
			Vector2.new(560, 1820),
			Vector2.new(700, 2680),
		},
	},
	{
		Name = "PrisonFerryRoute",
		Class = "BoatRoute",
		Points = { Vector2.new(1950, -2620), Vector2.new(2900, -2990) },
	},
} :: { Route }

-- Suburban streets laid out by hand, where the land is too steep or too far from
-- the main roads for streets to grow. Each end joins the nearest road, or closes
-- in a turning circle when IsDeadEnd is set. Later streets can join earlier ones.
Module.NeighborhoodStreets = {
	{
		Name = "ShorelineDrive",
		Neighborhood = "North Shore",
		IsDeadEnd = true,
		Points = {
			Vector2.new(-1276, -2724),
			Vector2.new(-1225, -2840),
			Vector2.new(-1240, -2960),
			Vector2.new(-1330, -3070),
			Vector2.new(-1480, -3170),
			Vector2.new(-1640, -3215),
			Vector2.new(-1830, -3230),
			Vector2.new(-2060, -3240),
			Vector2.new(-2250, -3260),
			Vector2.new(-2450, -3275),
			Vector2.new(-2600, -3285),
			Vector2.new(-2720, -3310),
			Vector2.new(-2900, -3350),
			Vector2.new(-3050, -3365),
		},
	},
	{
		Name = "BeachwoodStreet",
		Neighborhood = "Beachwood",
		Points = {
			Vector2.new(-1790, -2829),
			Vector2.new(-1805, -2960),
			Vector2.new(-1800, -3100),
			Vector2.new(-1790, -3227),
		},
	},
	{
		Name = "SeagrassStreet",
		Neighborhood = "Beachwood",
		Points = {
			Vector2.new(-1552, -2831),
			Vector2.new(-1545, -2960),
			Vector2.new(-1520, -3080),
			Vector2.new(-1500, -3174),
		},
	},
	{
		Name = "CoralStreet",
		Neighborhood = "Beachwood",
		Points = {
			Vector2.new(-1804, -3022),
			Vector2.new(-1670, -3035),
			Vector2.new(-1535, -3020),
		},
	},
	{
		Name = "CoralStreetEast",
		Neighborhood = "Beachwood",
		Points = {
			Vector2.new(-1537, -3008),
			Vector2.new(-1420, -2985),
			Vector2.new(-1258, -2985),
		},
	},
	{
		Name = "WillowDrive",
		Neighborhood = "Willow Park",
		Points = {
			Vector2.new(-2600, -2175),
			Vector2.new(-2595, -2290),
			Vector2.new(-2520, -2380),
			Vector2.new(-2430, -2405),
			Vector2.new(-2300, -2400),
			Vector2.new(-2190, -2340),
			Vector2.new(-2145, -2220),
			Vector2.new(-2157, -2069),
		},
	},
	{
		Name = "WillowCourt",
		Neighborhood = "Willow Park",
		Points = {
			Vector2.new(-2324, -2087),
			Vector2.new(-2335, -2230),
			Vector2.new(-2325, -2396),
		},
	},
	{
		Name = "BrookDrive",
		Neighborhood = "Willow Park",
		Points = {
			Vector2.new(-2205, -2345),
			Vector2.new(-2110, -2450),
			Vector2.new(-2080, -2600),
			Vector2.new(-2060, -2780),
			Vector2.new(-2040, -2950),
			Vector2.new(-2050, -3100),
			Vector2.new(-2080, -3242),
		},
	},
	{
		Name = "HeightsDrive",
		Neighborhood = "Solmare Heights",
		IsDeadEnd = true,
		Points = {
			Vector2.new(-3046, -2263),
			Vector2.new(-3030, -2350),
			Vector2.new(-2960, -2500),
			Vector2.new(-2880, -2640),
			Vector2.new(-2821, -2750),
			Vector2.new(-2835, -2850),
			Vector2.new(-2905, -2950),
			Vector2.new(-3000, -3080),
			Vector2.new(-3130, -3170),
			Vector2.new(-3260, -3220),
			Vector2.new(-3400, -3218),
			Vector2.new(-3520, -3140),
			Vector2.new(-3600, -3010),
			Vector2.new(-3620, -2900),
			Vector2.new(-3590, -2800),
			Vector2.new(-3560, -2690),
			Vector2.new(-3480, -2650),
			Vector2.new(-3380, -2690),
			Vector2.new(-3300, -2790),
		},
	},
	{
		Name = "SaddleRoad",
		Neighborhood = "Willow Park",
		Points = {
			Vector2.new(-2475, -2393),
			Vector2.new(-2560, -2470),
			Vector2.new(-2650, -2530),
			Vector2.new(-2740, -2610),
			Vector2.new(-2821, -2750),
		},
	},
	{
		Name = "SaddleRoadNorth",
		Neighborhood = "North Shore",
		Points = {
			Vector2.new(-2821, -2750),
			Vector2.new(-2760, -2850),
			Vector2.new(-2740, -2960),
			Vector2.new(-2700, -3090),
			Vector2.new(-2665, -3200),
			Vector2.new(-2655, -3297),
		},
	},
	{
		Name = "RidgeCircle",
		Neighborhood = "Ridge Circle",
		IsDeadEnd = true,
		Points = {
			Vector2.new(-2741, -2950),
			Vector2.new(-2620, -3035),
			Vector2.new(-2530, -3055),
			Vector2.new(-2430, -3035),
			Vector2.new(-2344, -2930),
			Vector2.new(-2360, -2825),
			Vector2.new(-2450, -2790),
			Vector2.new(-2500, -2850),
		},
	},
	{
		Name = "KnollRoad",
		Neighborhood = "The Knolls",
		Points = {
			Vector2.new(-3176, -1773),
			Vector2.new(-3120, -1680),
			Vector2.new(-3020, -1640),
			Vector2.new(-2930, -1590),
			Vector2.new(-2800, -1430),
			Vector2.new(-2682, -1360),
		},
	},
	{
		Name = "KnollCircle",
		Neighborhood = "The Knolls",
		Points = {
			Vector2.new(-3110, -1670),
			Vector2.new(-3220, -1630),
			Vector2.new(-3245, -1550),
			Vector2.new(-3190, -1420),
			Vector2.new(-3110, -1410),
			Vector2.new(-3040, -1540),
			Vector2.new(-3015, -1637),
		},
	},
	{
		Name = "SunsetDrive",
		Neighborhood = "Sunset Shores",
		Points = {
			Vector2.new(-3405, -2064),
			Vector2.new(-3530, -2110),
			Vector2.new(-3680, -2110),
			Vector2.new(-3770, -2010),
			Vector2.new(-3780, -1870),
			Vector2.new(-3770, -1740),
			Vector2.new(-3710, -1650),
			Vector2.new(-3690, -1517),
		},
	},
	{
		Name = "PalmCourt",
		Neighborhood = "Sunset Shores",
		IsDeadEnd = true,
		Points = {
			Vector2.new(-3690, -2103),
			Vector2.new(-3715, -2230),
			Vector2.new(-3690, -2370),
		},
	},
} :: { NeighborhoodStreet }

-- The beach island's streets, by the same rules. Coral Avenue runs down the middle,
-- in a stretch between each two of the island's links.
Module.BeachStreets = {
	{
		Name = "CoralAvenueNorth",
		Neighborhood = "North Shores",
		HasParking = true,
		Points = {
			Vector2.new(1880, -2232),
			Vector2.new(1900, -2100),
			Vector2.new(1945, -1900),
			Vector2.new(1965, -1650),
			Vector2.new(1950, -1352),
		},
	},
	{
		Name = "CoralAvenueUpper",
		Neighborhood = "Palmetto Row",
		HasParking = true,
		Points = {
			Vector2.new(1950, -1348),
			Vector2.new(1985, -1150),
			Vector2.new(1960, -900),
			Vector2.new(1935, -650),
			Vector2.new(1945, -452),
		},
	},
	{
		Name = "CoralAvenueCenter",
		Neighborhood = "Neon Mile",
		HasParking = true,
		Points = {
			Vector2.new(1945, -448),
			Vector2.new(1960, -200),
			Vector2.new(1985, 100),
			Vector2.new(1960, 350),
			Vector2.new(1945, 598),
		},
	},
	{
		Name = "CoralAvenueLower",
		Neighborhood = "Coral Village",
		HasParking = true,
		Points = {
			Vector2.new(1945, 602),
			Vector2.new(1925, 850),
			Vector2.new(1950, 1150),
			Vector2.new(1975, 1400),
			Vector2.new(1960, 1648),
		},
	},
	{
		Name = "CoralAvenueSouth",
		Neighborhood = "Southwind",
		HasParking = true,
		Points = {
			Vector2.new(1960, 1652),
			Vector2.new(1940, 1850),
			Vector2.new(1955, 2050),
			Vector2.new(1925, 2250),
		},
	},
	{
		Name = "PelicanStreet",
		Neighborhood = "North Shores",
		Points = {
			Vector2.new(1692, -1990),
			Vector2.new(1800, -2005),
			Vector2.new(1925, -1985),
		},
	},
	{
		Name = "TernStreet",
		Neighborhood = "North Shores",
		Points = {
			Vector2.new(1685, -1670),
			Vector2.new(1820, -1650),
			Vector2.new(1962, -1665),
		},
	},
	{
		Name = "MarlinStreet",
		Neighborhood = "North Shores",
		Points = {
			Vector2.new(1950, -1840),
			Vector2.new(2080, -1855),
			Vector2.new(2230, -1835),
		},
	},
	{
		Name = "DolphinStreet",
		Neighborhood = "North Shores",
		Points = {
			Vector2.new(1963, -1580),
			Vector2.new(2100, -1570),
			Vector2.new(2240, -1590),
		},
	},
	{
		Name = "IbisStreet",
		Neighborhood = "Palmetto Row",
		Points = {
			Vector2.new(1668, -1110),
			Vector2.new(1820, -1130),
			Vector2.new(1982, -1115),
		},
	},
	{
		Name = "HeronStreet",
		Neighborhood = "Palmetto Row",
		Points = {
			Vector2.new(1655, -790),
			Vector2.new(1800, -805),
			Vector2.new(1948, -790),
		},
	},
	{
		Name = "SunriseStreet",
		Neighborhood = "Palmetto Row",
		Points = {
			Vector2.new(1970, -1010),
			Vector2.new(2110, -1000),
			Vector2.new(2258, -1015),
		},
	},
	{
		Name = "MimosaStreet",
		Neighborhood = "Palmetto Row",
		Points = {
			Vector2.new(1940, -700),
			Vector2.new(2100, -715),
			Vector2.new(2264, -700),
		},
	},
	{
		Name = "LagoonStreet",
		Neighborhood = "Neon Mile",
		Points = {
			Vector2.new(1620, -180),
			Vector2.new(1790, -200),
			Vector2.new(1960, -190),
		},
	},
	{
		Name = "HarborStreet",
		Neighborhood = "Neon Mile",
		Points = {
			Vector2.new(1615, 110),
			Vector2.new(1790, 125),
			Vector2.new(1980, 110),
		},
	},
	{
		Name = "BayStreet",
		Neighborhood = "Neon Mile",
		Points = {
			Vector2.new(1640, 370),
			Vector2.new(1800, 355),
			Vector2.new(1958, 365),
		},
	},
	{
		Name = "TradewindStreet",
		Neighborhood = "Neon Mile",
		Points = {
			Vector2.new(1970, -60),
			Vector2.new(2110, -50),
			Vector2.new(2280, -60),
		},
	},
	{
		Name = "StarfishStreet",
		Neighborhood = "Neon Mile",
		Points = {
			Vector2.new(1965, 290),
			Vector2.new(2110, 300),
			Vector2.new(2272, 290),
		},
	},
	{
		Name = "CocoStreet",
		Neighborhood = "Coral Village",
		Points = {
			Vector2.new(1678, 840),
			Vector2.new(1800, 850),
			Vector2.new(1926, 835),
		},
	},
	{
		Name = "MangoStreet",
		Neighborhood = "Coral Village",
		Points = {
			Vector2.new(1690, 1100),
			Vector2.new(1820, 1085),
			Vector2.new(1946, 1100),
		},
	},
	{
		Name = "PapayaStreet",
		Neighborhood = "Coral Village",
		Points = {
			Vector2.new(1684, 1370),
			Vector2.new(1830, 1385),
			Vector2.new(1972, 1370),
		},
	},
	{
		Name = "SandpiperStreet",
		Neighborhood = "Coral Village",
		Points = {
			Vector2.new(1932, 950),
			Vector2.new(2080, 960),
			Vector2.new(2242, 945),
		},
	},
	{
		Name = "SeashellStreet",
		Neighborhood = "Coral Village",
		Points = {
			Vector2.new(1957, 1230),
			Vector2.new(2090, 1220),
			Vector2.new(2222, 1235),
		},
	},
	{
		Name = "DriftwoodStreet",
		Neighborhood = "Coral Village",
		Points = {
			Vector2.new(1970, 1480),
			Vector2.new(2080, 1490),
			Vector2.new(2200, 1480),
		},
	},
	{
		Name = "OspreyStreet",
		Neighborhood = "Southwind",
		Points = {
			Vector2.new(1668, 1900),
			Vector2.new(1800, 1890),
			Vector2.new(1940, 1900),
		},
	},
	{
		Name = "LighthouseStreet",
		Neighborhood = "Southwind",
		Points = {
			Vector2.new(1952, 1990),
			Vector2.new(2060, 2000),
			Vector2.new(2160, 1985),
		},
	},
} :: { NeighborhoodStreet }

-- Where ramps join the expressway to the arterial passing under it.
Module.Interchanges = {
	{ Road = "SuburbParkway", Near = Vector2.new(-1900, -2100) },
	{ Road = "CrosstownNorth", Near = Vector2.new(-2250, -750) },
	{ Road = "WestAvenue", Near = Vector2.new(-2325, 700) },
	{ Road = "PortRoad", Near = Vector2.new(-1200, 1655) },
}

Module.Docks = {
	{
		Name = "DowntownFerryDock",
		Position = Vector2.new(-215, -1700),
		Size = Vector2.new(190, 40),
	},
	{ Name = "MarinaFerryDock", Position = Vector2.new(-180, 1100), Size = Vector2.new(190, 40) },
	{ Name = "BeachFerryDock", Position = Vector2.new(1950, -2530), Size = Vector2.new(40, 190) },
	{ Name = "LuxuryIslandDock", Position = Vector2.new(99, -3340), Size = Vector2.new(40, 190) },
	{ Name = "ResortIslandDock", Position = Vector2.new(1040, -2420), Size = Vector2.new(40, 190) },
	{ Name = "FishingIslandDock", Position = Vector2.new(60, 160), Size = Vector2.new(40, 190) },
	{ Name = "MangroveIslandDock", Position = Vector2.new(900, 200), Size = Vector2.new(40, 190) },
	{ Name = "RemoteIslandDock", Position = Vector2.new(700, 2770), Size = Vector2.new(40, 190) },
	{ Name = "PrisonDock", Position = Vector2.new(2900, -3080), Size = Vector2.new(40, 190) },
} :: { Dock }

local CONCRETE = Color3.fromRGB(175, 172, 165)
local WHITE = Color3.fromRGB(240, 236, 225)
local RED = Color3.fromRGB(200, 60, 50)

Module.Landmarks = {
	{
		Place = "FinancialDistrict",
		Name = "SkylineTower",
		Position = Vector2.new(-900, -1130),
		Size = Vector3.new(140, 640, 140),
		Color = Color3.fromRGB(60, 120, 210),
	},
	{
		Place = "FinancialDistrict",
		Name = "PoliceHeadquarters",
		Position = Vector2.new(-1490, -1580),
		Size = Vector3.new(200, 90, 150),
		Color = Color3.fromRGB(40, 60, 120),
	},
	{
		Place = "CommercialDistrict",
		Name = "GrandMall",
		Position = Vector2.new(-1810, 0),
		Size = Vector3.new(420, 80, 300),
		Color = Color3.fromRGB(250, 190, 80),
	},
	{
		Place = "ResidentialSuburbs",
		Name = "SuburbWaterTower",
		Position = Vector2.new(-3250, -2600),
		Size = Vector3.new(70, 180, 70),
		Color = WHITE,
	},
	{
		Place = "Southside",
		Name = "SouthsideCourts",
		Position = Vector2.new(-3200, 300),
		Size = Vector3.new(260, 8, 200),
		Color = Color3.fromRGB(210, 100, 60),
	},
	{
		Place = "IndustrialDistrict",
		Name = "PortCraneNorth",
		Position = Vector2.new(-290, 2300),
		Size = Vector3.new(60, 240, 60),
		Color = Color3.fromRGB(40, 90, 180),
	},
	{
		Place = "IndustrialDistrict",
		Name = "PortCraneSouth",
		Position = Vector2.new(-290, 2750),
		Size = Vector3.new(60, 240, 60),
		Color = Color3.fromRGB(40, 90, 180),
	},
	{
		Place = "MarinaDistrict",
		Name = "MarinaPavilion",
		Position = Vector2.new(-650, 1130),
		Size = Vector3.new(130, 60, 130),
		Color = Color3.fromRGB(230, 110, 70),
	},
	{
		Place = "SolmareBeach",
		Name = "BeachGrandHotel",
		Position = Vector2.new(1950, 150),
		Size = Vector3.new(180, 260, 180),
		Color = Color3.fromRGB(255, 130, 170),
	},
	{
		Place = "PrisonIsland",
		Name = "MainCellBlock",
		Position = Vector2.new(2900, -3560),
		Size = Vector3.new(300, 80, 160),
		Color = CONCRETE,
	},
	{
		Place = "PrisonIsland",
		Name = "WatchTowerWest",
		Position = Vector2.new(2570, -3500),
		Size = Vector3.new(36, 130, 36),
		Color = CONCRETE,
	},
	{
		Place = "PrisonIsland",
		Name = "WatchTowerEast",
		Position = Vector2.new(3180, -3400),
		Size = Vector3.new(36, 130, 36),
		Color = CONCRETE,
	},
	{
		Place = "LuxuryIsland",
		Name = "HilltopMansion",
		Position = Vector2.new(99, -3690),
		Size = Vector3.new(130, 50, 90),
		Color = WHITE,
	},
	{
		Place = "ResortIsland",
		Name = "ResortHotel",
		Position = Vector2.new(1040, -2750),
		Size = Vector3.new(200, 110, 90),
		Color = Color3.fromRGB(225, 130, 90),
	},
	{
		Place = "FishingIsland",
		Name = "Lighthouse",
		Position = Vector2.new(180, -80),
		Size = Vector3.new(36, 150, 36),
		Color = RED,
	},
	{
		Place = "MangroveIsland",
		Name = "ObservationTower",
		Position = Vector2.new(900, -200),
		Size = Vector3.new(30, 90, 30),
		Color = Color3.fromRGB(120, 85, 55),
	},
	{
		Place = "RemoteIsland",
		Name = "RustedWaterTower",
		Position = Vector2.new(700, 3080),
		Size = Vector3.new(50, 140, 50),
		Color = Color3.fromRGB(130, 75, 50),
	},
} :: { Landmark }

Module.IslandLabels = {
	{ Text = "Prison Island", Position = Vector2.new(2900, -4020), Height = 260 },
	{ Text = "Luxury Island", Position = Vector2.new(99, -4250), Height = 180 },
	{ Text = "Resort Island", Position = Vector2.new(1040, -3120), Height = 220 },
	{ Text = "Fishing Island", Position = Vector2.new(60, -430), Height = 230 },
	{ Text = "Mangrove Island", Position = Vector2.new(900, -690), Height = 200 },
	{ Text = "Remote Island", Position = Vector2.new(700, 3530), Height = 240 },
	{ Text = "North Causeway", Position = Vector2.new(585, -1500), Height = 130 },
	{ Text = "South Causeway", Position = Vector2.new(560, 1500), Height = 130 },
	{ Text = "Prison Bridge", Position = Vector2.new(2620, -2700), Height = 130 },
} :: { PlaceLabel }

Module.SpawnPosition = Vector2.new(-1080, -1240)

const SMOOTHING_PASSES = 2
const BORDER_WANDER = 260

--[[
	Rounds a line of points by cutting its corners (Chaikin's algorithm). An
	open line keeps its two end points.
]]
function Module.smoothPoints(points: { Vector2 }, isClosed: boolean): { Vector2 }
	local current = points
	for _ = 1, SMOOTHING_PASSES do
		local smoothed = {}
		local last = if isClosed then #current else #current - 1
		for index = 1, last do
			local from, to = current[index], current[index % #current + 1]
			local isFirst = not isClosed and index == 1
			local isLast = not isClosed and index == last
			table.insert(smoothed, if isFirst then from else from:Lerp(to, 0.25))
			table.insert(smoothed, if isLast then to else from:Lerp(to, 0.75))
		end
		current = smoothed
	end
	return current
end

--[[
	Returns the mainland district at a point and how close the point is to that
	district's core, from 0 at its edge to 1. Returns nil outside the city.
]]
function Module.getDistrictAt(position: Vector2): (District?, number)
	-- Noise bends the borders so districts run into each other unevenly.
	local wander = Vector2.new(
		math.noise(position.X / 330, position.Y / 330, 11),
		math.noise(position.X / 330, position.Y / 330, 23)
	) * BORDER_WANDER
	local point = position + wander
	local nearest, nearestGap, closeness = nil :: District?, 90, 0
	for _, district in Module.Districts do
		for _, zone in district.Zones do
			local distance = (point - zone.Center).Magnitude
			if distance - zone.Radius < nearestGap then
				nearest = district
				nearestGap = distance - zone.Radius
				closeness = math.clamp(1 - distance / zone.Radius, 0, 1)
			end
		end
	end
	return nearest, closeness
end

--[[
	Whether a point is in the named district, the beach island included.
]]
function Module.isInDistrict(position: Vector2, name: string): boolean
	const ISLAND_WEST, ISLAND_NORTH = 1400, -2550
	if position.X > ISLAND_WEST then
		return name == Module.BeachDistrict.Name and position.Y > ISLAND_NORTH
	end
	local district = Module.getDistrictAt(position)
	return district ~= nil and district.Name == name
end

return Module

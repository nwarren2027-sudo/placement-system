--!strict

const PropertyCatalog = require("./PropertyCatalog")

export type Mount = "Floor" | "Rug" | "Wall" | "Surface"
export type Group = "Seats" | "Tables" | "Bedroom" | "Kitchen" | "Fun" | "Decor"
export type Item = {
	Name: string,
	Price: number,
	Group: Group,
	Mount: Mount,
	-- The model in MapTools.Props that it is made from.
	Model: string,
}
export type Style = {
	Name: string,
	Price: number,
	Color: Color3,
	Material: Enum.Material?,
	Upgrade: string?,
}
export type Upgrade = { Name: string, Icon: string, Text: string, Prices: { number } }

local rgb = Color3.fromRGB

local Module = {}

Module.Groups = { "Seats", "Tables", "Bedroom", "Kitchen", "Fun", "Decor" } :: { Group }
-- How many pieces each kind of home holds.
Module.Limits = {
	Apartment = 40,
	House = 60,
	Penthouse = 90,
	Mansion = 140,
} :: { [PropertyCatalog.Kind]: number }
-- Storage slots for each level of the Storage upgrade.
Module.StorageStep = 10

local function item(name: string, model: string, group: Group, price: number, mount: Mount?): Item
	return { Name = name, Model = model, Group = group, Price = price, Mount = mount or "Floor" }
end

-- Every key below is saved with players. Never rename or reuse one.
Module.Items = {
	Couch = item("Couch", "Couch_Double", "Seats", 900),
	ArmChair = item("Armchair", "ArmChair", "Seats", 350),
	DiningChair = item("Dining chair", "Kitchen_DiningChair", "Seats", 90),
	BarStool = item("Bar stool", "Kitchen_BarStool", "Seats", 110),
	OfficeChair = item("Office chair", "Study_OfficeChair", "Seats", 180),
	Lounger = item("Lounger", "Lounger", "Seats", 260),
	WoodBench = item("Wood bench", "WoodBench", "Seats", 150),
	DinerBooth = item("Diner booth", "DinerBooth", "Seats", 620),
	RoundTable = item("Round table", "CafeTable", "Tables", 160),
	CoffeeTable = item("Coffee table", "Furniture_CoffeeTable", "Tables", 240),
	Desk = item("Desk", "Furniture_Study_Desk", "Tables", 480),
	DraftingTable = item("Drawing table", "Furniture_DraftingTable", "Tables", 540),
	Bed = item("Double bed", "Bed", "Bedroom", 1100),
	BunkBed = item("Bunk bed", "BunkBed", "Bedroom", 900),
	BedsideTable = item("Bedside table", "BedsideTable", "Bedroom", 140),
	Dresser = item("Dresser (storage)", "Dresser", "Bedroom", 380),
	CoatRack = item("Coat rack", "Furniture_FloorCoatRack", "Bedroom", 80),
	Bookshelf = item("Bookshelf", "Furniture_Bookshelf_A", "Bedroom", 320),
	FilingCabinet = item("File cabinet", "FilingCabinet", "Bedroom", 160),
	Locker = item("Locker", "Locker", "Bedroom", 120),
	Fridge = item("Fridge", "Fridge", "Kitchen", 950),
	Stove = item("Stove", "Stove", "Kitchen", 700),
	WashingMachine = item("Washer", "WashingMachine", "Kitchen", 620),
	Espresso = item("Espresso maker", "Espresso", "Kitchen", 450, "Surface"),
	CoffeeMachine = item("Coffee maker", "CoffeeMachine", "Kitchen", 120, "Surface"),
	PoolTable = item("Pool table", "PoolTable", "Fun", 1800),
	Jukebox = item("Jukebox", "Jukebox", "Fun", 2400),
	BenchPress = item("Bench press", "BenchPress", "Fun", 800),
	ExerciseBench = item("Gym bench", "ExerciseBench", "Fun", 600),
	SurfRack = item("Surfboards", "SurfRack", "Fun", 750),
	Bicycle = item("Bicycle", "BicycleCoral", "Fun", 300),
	Computer = item("Computer", "Computer", "Fun", 1200, "Surface"),
	Radio = item("Radio", "Radio", "Fun", 90, "Surface"),
	Lamp = item("Table lamp", "Table_Lamp_Square_On", "Decor", 120, "Surface"),
	HousePlant = item("Tall plant", "HousePlant", "Decor", 90),
	PottedPlant = item("Leafy plant", "PottedPlant", "Decor", 140),
	Rug = item("Large rug", "Rug 2", "Decor", 260, "Rug"),
	Carpet = item("Carpet", "Carpet 1", "Decor", 220, "Rug"),
	CoastPainting = item("Coast painting", "ArtCoast", "Decor", 300, "Wall"),
	BoatPainting = item("Boat painting", "ArtBoats", "Decor", 300, "Wall"),
	CorkBoard = item("Cork board", "CorkBoard", "Decor", 60, "Wall"),
	ChalkBoard = item("Chalkboard", "ChalkBoard", "Decor", 80, "Wall"),
} :: { [string]: Item? }

const WALL_PRICE, FLOOR_PRICE = 400, 250

local function wall(name: string, color: Color3): Style
	return { Name = `{name} walls`, Price = WALL_PRICE, Color = color }
end

local function floor(name: string, color: Color3, material: Enum.Material): Style
	return { Name = name, Price = FLOOR_PRICE, Color = color, Material = material }
end

local function light(name: string, color: Color3): Style
	return { Name = `{name} lights`, Price = 0, Color = color, Upgrade = "Lights" }
end

-- Floors are for one room, the rest for the whole home.
Module.Styles = {
	Walls = {
		Cream = wall("Cream", rgb(238, 228, 208)),
		White = wall("White", rgb(242, 242, 240)),
		Sand = wall("Sand", rgb(214, 190, 156)),
		Coral = wall("Coral", rgb(240, 158, 140)),
		Blush = wall("Blush", rgb(240, 198, 202)),
		Mint = wall("Mint", rgb(178, 218, 200)),
		Teal = wall("Teal", rgb(72, 142, 142)),
		Sky = wall("Sky", rgb(172, 206, 228)),
		Lilac = wall("Lilac", rgb(198, 186, 220)),
		Slate = wall("Slate", rgb(82, 94, 108)),
	},
	Floors = {
		Oak = floor("Oak floor", rgb(176, 132, 92), Enum.Material.WoodPlanks),
		Walnut = floor("Walnut floor", rgb(104, 72, 50), Enum.Material.WoodPlanks),
		Driftwood = floor("Driftwood floor", rgb(172, 164, 152), Enum.Material.WoodPlanks),
		Marble = floor("White marble floor", rgb(232, 228, 220), Enum.Material.Marble),
		BlackMarble = floor("Black marble floor", rgb(58, 60, 66), Enum.Material.Marble),
		Tile = floor("White tile floor", rgb(214, 222, 222), Enum.Material.CeramicTiles),
		AquaTile = floor("Aqua tile floor", rgb(118, 190, 190), Enum.Material.CeramicTiles),
		Terracotta = floor("Clay tile floor", rgb(190, 112, 82), Enum.Material.CeramicTiles),
		GrayCarpet = floor("Gray carpet", rgb(112, 118, 128), Enum.Material.Carpet),
		CoralCarpet = floor("Coral carpet", rgb(206, 124, 110), Enum.Material.Carpet),
	},
	Lights = {
		Warm = light("Warm", rgb(255, 226, 190)),
		Bright = light("Bright", rgb(244, 248, 255)),
		Sunset = light("Sunset", rgb(255, 158, 110)),
		Ocean = light("Ocean", rgb(104, 226, 220)),
		Flamingo = light("Flamingo", rgb(255, 140, 190)),
		Violet = light("Violet", rgb(176, 142, 255)),
	},
} :: { [string]: { [string]: Style? } }

Module.Upgrades = {
	Storage = {
		Name = "More storage",
		Icon = "📦",
		Text = `+{Module.StorageStep} storage each time`,
		Prices = { 4000, 9000, 18000 },
	},
	Lights = {
		Name = "Smart lights",
		Icon = "💡",
		Text = "Change the color of your lights",
		Prices = { 2500 },
	},
	Alarm = {
		Name = "Door camera",
		Icon = "🔔",
		Text = "Tells you who comes in",
		Prices = { 1500 },
	},
} :: { [string]: Upgrade? }

return Module

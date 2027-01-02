--!strict

--[[
	Southside: five older neighborhoods built from the Modular Building Kit, each
	with its own colors, trades, and one building fit to be a crew's headquarters.
	A place belongs to the territory whose center is nearest.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldCommercial = require("./WorldCommercial")
const WorldInfill = require("./WorldInfill")
const WorldKit = require("./WorldKit")
const WorldLayout = require("./WorldLayout")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")
const WorldSites = require("./WorldSites")
const WorldStreetscape = require("./WorldStreetscape")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site
type Use =
	"Apartments"
	| "Barber"
	| "Books"
	| "CommunityHall"
	| "Diner"
	| "Grocery"
	| "Headquarters"
	| "Records"
	| "Warehouse"
	| "Workshop"
export type Territory = {
	Name: string,
	Label: string,
	Center: Vector2,
	Accent: Color3,
	Walls: { Color3 },
	Trim: Color3,
	Ground: { WorldKit.Style },
	Upper: { WorldKit.Style },
	Uses: { Use },
	Headquarters: string,
}

const DISTRICT = "Southside"
const SEED = 808
const YARD = 12

const CREAM = Color3.fromRGB(250, 244, 228)
const CHARCOAL = Color3.fromRGB(46, 48, 52)
const WOOD_FLOOR = Color3.fromRGB(150, 112, 78)
const SHOP_FLOOR = Color3.fromRGB(204, 198, 186)
const PAVING: WorldArchitecture.Surface = {
	Color = Color3.fromRGB(190, 184, 172),
	Material = Enum.Material.Pavement,
}
const LINE = Color3.fromRGB(240, 238, 232)

local rgb = Color3.fromRGB

local Module = {}

Module.Territories = {
	{
		Name = "Brickyard",
		Label = "The Brickyard",
		Center = Vector2.new(-3620, -520),
		Accent = rgb(168, 52, 44),
		Walls = { rgb(150, 82, 64), rgb(124, 72, 58), rgb(172, 108, 84), rgb(110, 84, 72) },
		Trim = rgb(214, 202, 182),
		Ground = { "A", "D" },
		Upper = { "A", "B" },
		Uses = {
			"Apartments",
			"Workshop",
			"Apartments",
			"Grocery",
			"Warehouse",
			"Barber",
			"Apartments",
			"Workshop",
		},
		Headquarters = "Brickyard Social Club",
	},
	{
		Name = "PalmettoRow",
		Label = "Palmetto Row",
		Center = Vector2.new(-2790, -620),
		Accent = rgb(38, 128, 118),
		Walls = { rgb(236, 178, 150), rgb(158, 206, 194), rgb(240, 218, 160), rgb(222, 160, 160) },
		Trim = rgb(246, 242, 232),
		Ground = { "B", "C" },
		Upper = { "C", "D" },
		Uses = {
			"Apartments",
			"Diner",
			"Apartments",
			"Records",
			"Barber",
			"Apartments",
			"Grocery",
			"Books",
		},
		Headquarters = "Palmetto Billiards",
	},
	{
		Name = "Courtside",
		Label = "Courtside",
		Center = Vector2.new(-3520, 330),
		Accent = rgb(224, 122, 38),
		Walls = { rgb(196, 148, 96), rgb(108, 134, 156), rgb(206, 186, 150), rgb(152, 100, 78) },
		Trim = rgb(232, 226, 214),
		Ground = { "D", "B" },
		Upper = { "B", "A" },
		Uses = {
			"Apartments",
			"Grocery",
			"Apartments",
			"CommunityHall",
			"Barber",
			"Apartments",
			"Diner",
			"Workshop",
		},
		Headquarters = "Courtside Boxing Gym",
	},
	{
		Name = "TidewaterYards",
		Label = "Tidewater Yards",
		Center = Vector2.new(-2620, 1080),
		Accent = rgb(44, 92, 150),
		Walls = { rgb(130, 138, 142), rgb(98, 124, 142), rgb(168, 158, 140), rgb(142, 92, 72) },
		Trim = rgb(198, 198, 192),
		Ground = { "D", "A" },
		Upper = { "D", "A" },
		Uses = { "Warehouse", "Workshop", "Apartments", "Warehouse", "Diner", "Workshop" },
		Headquarters = "Tidewater Salvage",
	},
	{
		Name = "OldMercado",
		Label = "Old Mercado",
		Center = Vector2.new(-2860, 180),
		Accent = rgb(122, 58, 124),
		Walls = { rgb(232, 206, 158), rgb(210, 132, 96), rgb(178, 190, 160), rgb(226, 214, 196) },
		Trim = rgb(120, 86, 62),
		Ground = { "C", "A" },
		Upper = { "A", "C" },
		Uses = {
			"Diner",
			"Apartments",
			"Records",
			"Grocery",
			"Apartments",
			"Barber",
			"Books",
		},
		Headquarters = "Mercado Ballroom",
	},
} :: { Territory }

const NAMES: { [string]: { string } } = {
	Apartments = {
		"Alder Court",
		"The Marlow",
		"Pelican House",
		"Dorsey Flats",
		"The Wexford",
		"Hibiscus Arms",
		"Linden Walkups",
		"The Carrow",
	},
	Barber = { "Fade Theory", "Corner Cuts", "Second Chair Barbers", "Clean Line Barbers" },
	Books = { "Second Story Books", "Dog-Eared Books" },
	CommunityHall = { "Southside Community Hall" },
	Diner = { "Mama Odile's", "Blue Plate Diner", "Night Shift Cafe", "Sofrito Kitchen" },
	Grocery = { "Sunrise Grocery", "Corner Basket", "Baptiste Market", "Two Palms Bodega" },
	Records = { "Low Tide Records", "Keepsake Pawn", "Needle & Groove" },
	Warehouse = { "Harlan Storage", "Tideline Freight", "Bay Dry Goods" },
	Workshop = { "Rook's Auto", "Torque & Sons", "Ironside Welding", "Sal's Tire Shop" },
}

local box = WorldArchitecture.box
local sign = WorldArchitecture.sign

local function put(
	site: Site,
	name: string,
	x: number,
	z: number,
	degrees: number,
	height: number?
): Model
	local spot = CFrame.new(x, (height or 0) + 0.12, z) * CFrame.Angles(0, math.rad(degrees), 0)
	return WorldProps.place(name, site.Frame * spot, site.Model)
end

local function getTerritory(position: Vector2): Territory
	local best = Module.Territories[1]
	for _, territory in Module.Territories do
		if (territory.Center - position).Magnitude < (best.Center - position).Magnitude then
			best = territory
		end
	end
	return best
end

--[[
	Room layouts. Each keeps clear of the door, which is in the middle or up to 8
	studs left of it. Workshops, warehouses, and headquarters also keep the right
	side for vehicles.
]]
const ROOMS: { [string]: (site: Site, x: number, z: number, random: Random) -> () } = {
	Apartments = function(site, x, z)
		put(site, "Carpet 1", -x + 10, 0, 90)
		put(site, "Couch_Double", -x + 3, 0, -90)
		put(site, "Furniture_CoffeeTable", -x + 9, 0, 90)
		put(site, "ArmChair", -x + 14, 0, 90)
		put(site, "PlanterSquare", -x + 6, z - 4, 0)
		put(site, "ArtBoats", -x + 0.3, 0, -90, 5)
		for index = 0, 2 do
			put(site, "LockerDoor", x - 0.6, -z + 9 + index * 2.8, 0)
			put(site, "Furniture_Bookshelf_A", x - 1.4, 2 + index * 5, 90)
		end
		put(site, "Furniture_Study_Desk", x - 9, z - 6, 0)
		put(site, "Study_OfficeChair", x - 9, z - 2.5, 0)
		put(site, "CorkBoard", x - 9, z - 0.3, 0, 5)
		put(site, "Furniture_FloorCoatRack", x - 2.5, -z + 4, 90)
	end,
	Barber = function(site, x, z)
		for index = -1, 1 do
			put(site, "ArmChair", x - 6, index * 6.5, 90)
			put(site, "ShopShelfB", x - 1, index * 6.5, 90)
		end
		put(site, "WoodBench", -x + 2, -3, -90)
		put(site, "WoodBench", -x + 2, 5, -90)
		put(site, "ShopCounter", -9, z - 5, 0)
		put(site, "ArtCoast", 0, z - 0.3, 0, 5)
	end,
	Books = function(site, x, z)
		for index = -3, 3 do
			put(site, "Furniture_Bookshelf_A", index * 5.4, z - 1.5, 0)
		end
		put(site, "Rug 2", -x + 9, -1, 0)
		put(site, "ArmChair", -x + 5, -1, -90)
		put(site, "Table_Lamp_Square_On", -x + 3, 4, 0)
		for _, turn in { 90, -90 } do
			local offset = if turn == 90 then -1.2 else 1.2
			put(site, "Furniture_Bookshelf_A", x - 9 + offset, -1, turn)
		end
		put(site, "ShopCounter", x - 9, -z + 11, 90)
	end,
	CommunityHall = function(site, x, z)
		for row = 0, 2 do
			for seat = 1, 5 do
				for _, side in { -1, 1 } do
					put(site, "Kitchen_DiningChair", side * (3 + seat * 3.4), -3 + row * -4, 180)
				end
			end
		end
		put(site, "ChalkBoard", 0, z - 0.4, 0, 4.5)
		put(site, "ShopCounter", 0, z - 6, 0)
		put(site, "CorkBoard", -14, z - 0.3, 0, 5)
		put(site, "ArtBoats", 14, z - 0.3, 0, 5)
		put(site, "CoffeeMachine", x - 3, z - 3, 0, 3)
		put(site, "ShopCounter", x - 4, z - 3, 0)
	end,
	Diner = function(site, x, z)
		for index = -2, 2 do
			put(site, "ShopCounter", index * 5, z - 6, 0)
			put(site, "Kitchen_BarStool", index * 5, z - 9, 180)
		end
		put(site, "CoffeeMachine", 0, z - 6, 0, 3)
		put(site, "Espresso", 5, z - 6, 0, 3)
		put(site, "ChalkBoard", 0, z - 0.3, 0, 7)
		for _, side in { -1, 1 } do
			for index = 0, (x - 12) // 9 do
				local tableX = side * (11 + index * 9)
				for tableZ = -z + 12, z - 14, 9 do
					put(site, "CafeTable", tableX, tableZ, 0)
					put(site, "Kitchen_DiningChair", tableX - 3, tableZ, -90)
					put(site, "Kitchen_DiningChair", tableX + 3, tableZ, 90)
				end
			end
		end
	end,
	Grocery = function(site, x, z)
		for _, side in { -1, 1 } do
			for index = 0, (x - 12) // 8 do
				for row = 0, 2 do
					local spot = -z + 13 + row * 5.1
					put(site, "ShopShelfA", side * (11 + index * 8), spot, side * 90)
				end
			end
		end
		put(site, "PastryCase", 3.4, z - 4, 0)
		put(site, "ShopCounter", -3, z - 4, 0)
		put(site, "Kiosk", -x + 4, z - 3, 0)
	end,
	Records = function(site, x, z)
		for _, side in { -1, 1 } do
			for row = 0, 3 do
				put(site, "Display_Case_Half", side * (x - 2), -z + 6 + row * 4, side * 90)
			end
			put(site, "Metal Shelf", side * 12, z - 1.5, 0)
			put(site, "Display_Case_Wide", side * 12, -1, 0)
		end
		put(site, "ShopCounter", 0, z - 6, 0)
		put(site, "Radio", 0, z - 6, 0, 3)
		put(site, "ArtBoats", 0, z - 0.3, 0, 5)
	end,
	Warehouse = function(site, x, z, random)
		for column = 0, (x - 8) // 10 do
			for row = 0, (z * 2 - 12) // 10 do
				local spotX, spotZ = -x + 5 + column * 10, z - 5 - row * 10
				put(site, "Pallet", spotX, spotZ, 0)
				for index = 0, random:NextInteger(1, 5) do
					local names = { "BoxSmall", "BoxSmall", "BoxFlat" }
					local name = names[random:NextInteger(1, #names)]
					local offset = Vector2.new(index % 3 * 2.4 - 2.4, index // 3 * 2.4 - 1.2)
					put(site, name, spotX + offset.X, spotZ + offset.Y, 0, 1)
				end
			end
		end
		put(site, "Metal Shelf", 6, z - 1.5, 0)
		put(site, "Furniture_Ladder", 12, z - 1, 0)
	end,
	Workshop = function(site, x, z)
		for index = 0, 2 do
			put(site, "Metal Shelf", -x + 5 + index * 7, z - 1.5, 0)
			put(site, "StreetBarrel", -x + 2.5, -z + 5 + index * 3.6, 0)
		end
		put(site, "Furniture_DraftingTable", -x + 9, 1, 0)
		put(site, "Furniture_Ladder", 6, z - 1, 0)
		put(site, "BoxOpenA", 10, z - 2.5, 20)
		put(site, "CorkBoard", -x + 0.4, 2, -90, 5)
	end,
	Headquarters = function(site, x, z)
		put(site, "Rug 2", -x + 12, z - 12, 0)
		put(site, "Couch_Double", -x + 12, z - 6, 0)
		put(site, "Furniture_CoffeeTable", -x + 12, z - 11, 0)
		put(site, "ArmChair", -x + 5, z - 11, -90)
		put(site, "ArmChair", -x + 19, z - 11, 90)
		put(site, "ArtCoast", -x + 12, z - 0.3, 0, 6)
		put(site, "Furniture_Study_Desk", 4, z - 7, 0)
		put(site, "Study_OfficeChair", 4, z - 3.5, 0)
		put(site, "ArtBoats", 4, z - 0.3, 0, 6)
		for index = 0, 2 do
			put(site, "Display_Case_Half", x - 2, z - 4 - index * 4, 90)
		end
		put(site, "Radio", x - 7, z - 3, 0)
		put(site, "CorkBoard", -x + 0.4, 0, -90, 5)
		for index = 0, 2 do
			put(site, "LockerDoor", -x + 0.6, -z + 5 + index * 3, 180)
			put(site, "Kitchen_BarStool", -x + 11 + index * 4, -z + 8.5, 0)
			put(site, "ShopCounter", -x + 10.5 + index * 5, -z + 5.5, 180)
		end
	end,
}
const HAS_WOOD_FLOOR = { Apartments = true, Books = true, Headquarters = true } :: {
	[string]: boolean?,
}
const GARAGES = { Workshop = 1, Warehouse = 1, Headquarters = 1 } :: { [string]: number? }

local function furnish(site: Site, use: Use, random: Random)
	local x, z = site.Width / 2 - 1.8, site.Depth / 2 - 1.8
	local isShop = GARAGES[use] == nil
	if isShop or use == "Headquarters" then
		box(
			site,
			"RoomFloor",
			Vector3.new(0, 0.05, 0),
			Vector3.new(x * 2, 0.16, z * 2),
			if HAS_WOOD_FLOOR[use] then WOOD_FLOOR else SHOP_FLOOR,
			if HAS_WOOD_FLOOR[use] then Enum.Material.WoodPlanks else Enum.Material.Marble
		)
	end
	ROOMS[use](site, x, z, random)
	for _, side in { -1, 1 } do
		for _, half in { -1, 1 } do
			put(site, "CeilingLight", side * site.Width / 4, half * site.Depth / 4, 0, 7.8)
		end
	end
end

-- Bins, crates, and laundry against the back wall. The alley beyond stays open.
local function dressAlley(site: Site, hasLaundry: boolean, random: Random)
	const BINS = { "DumpsterClosed", "DumpsterOpen", "DumpsterClosed" }
	const LITTER = { "TrashBagA", "TrashBagB", "TrashBagC", "BoxFlat", "BoxOpenB", "TrashCan" }
	local back = site.Depth / 2
	local binX = random:NextNumber(-0.3, 0.3) * site.Width
	put(site, BINS[random:NextInteger(1, #BINS)], binX, back + 4, 180)
	for _, side in { -1, 1 } do
		local name = LITTER[random:NextInteger(1, #LITTER)]
		put(site, name, binX + side * 6.4, back + 3, random:NextInteger(0, 360))
	end
	if hasLaundry then
		for floor = 1, 2 do
			local line = if floor == 1 then "WashingLineA" else "WashingLineB"
			put(site, line, -binX * floor, back + 1.4, 180, floor * WorldKit.Floor + 1.5)
		end
	end
	local palletX = if binX > 0 then binX - 14 else binX + 14
	put(site, "Pallet", palletX, back + 4.6, 0)
	put(site, "BoxSmall", palletX, back + 4.6, 15, 1)
	put(site, "PowerBox", palletX + (if binX > 0 then -7 else 7), back + 2.4, 180)
end

local function dressFront(site: Site, built: WorldKit.Built, use: Use, random: Random)
	const STREET = { "TrashCan", "PayPhones", "ATM", "WoodBench", "BoxSmall", "Kiosk" }
	const DOOR_CLEARANCE = 9
	local front = -site.Depth / 2
	if use == "Barber" then
		put(site, "BarberPole", built.DoorX + 4, front - 1.4, 0, 5)
	end
	-- Past 45 studs the forecourt narrows to a path.
	if site.Gap < 14 or site.Gap > 45 or #built.GarageXs > 0 then
		return
	end
	for _, side in { -1, 1 } do
		local name = if use == "Diner" and side == 1
			then "HotdogStand"
			else STREET[random:NextInteger(1, #STREET)]
		local x = side * (site.Width / 2 - 5)
		if math.abs(x - built.DoorX) > DOOR_CLEARANCE then
			put(site, name, x, front - 3.6, 0)
		end
	end
end

local function buildLot(
	lotSite: Site,
	lotHeight: number,
	territory: Territory,
	use: Use,
	name: string,
	index: number,
	random: Random
)
	local site = WorldKit.fitSite(lotSite, YARD)
	local garages = GARAGES[use] or 0
	-- On a small or distant lot the planters and benches would block the door.
	local hasRoom = lotSite.Width >= 50 and lotSite.Gap >= 14 and lotSite.Gap <= 45
	local isPlanted = garages == 0 and hasRoom
	WorldArchitecture.grounds(lotSite, if isPlanted then random else nil)
	local heightFloors = math.clamp(math.round(lotHeight / 15) - 1, 1, 4)
	local floors = heightFloors
	if use == "Warehouse" or use == "Workshop" then
		floors = index % 2
	elseif use == "Headquarters" then
		floors = 2
	elseif use ~= "Apartments" then
		floors = math.min(heightFloors, 2)
	end
	const AWNINGS = { "AwningA", "AwningC", "AwningB" } :: { "AwningA" | "AwningB" | "AwningC" }
	local isHeadquarters = use == "Headquarters"
	local wall = territory.Walls[index % #territory.Walls + 1]
	local spec: WorldKit.Spec = {
		Ground = territory.Ground[index % #territory.Ground + 1],
		Upper = if use == "Warehouse"
			then "E"
			else territory.Upper[index // 2 % #territory.Upper + 1],
		Floors = floors,
		Garages = garages,
		Look = {
			Wall = wall,
			Ground = if isHeadquarters then CHARCOAL else wall:Lerp(CHARCOAL, 0.22),
			Trim = territory.Trim,
			Accent = territory.Accent,
		},
		HasFireEscape = use == "Apartments" and index % 3 ~= 0,
		HasBalconies = use == "Apartments" and index % 3 == 0,
		Awning = if garages == 0 and use ~= "Apartments" then AWNINGS[index % 3 + 1] else nil,
	}
	local built = WorldKit.build(site, spec)
	WorldKit.dressRoof(site, built.Top, random)
	furnish(site, use, random)
	for _, x in built.GarageXs do
		const CARS = { "MuscleCar", "Sedan", "Van" }
		local car = if isHeadquarters then "MuscleCar" else CARS[index % #CARS + 1]
		put(site, car, x, -site.Depth / 2 + 14, 0)
		WorldArchitecture.driveway(site, x, 11)
	end
	dressAlley(site, use == "Apartments" and floors >= 2, random)
	dressFront(site, built, use, random)

	local front = -site.Depth / 2 - 1.3
	if isHeadquarters then
		WorldKit.addBillboard(site, spec, built.Top)
		sign(
			site,
			name,
			Vector3.new(0, built.Top + 12.7, -site.Depth / 2 + 5.2),
			Vector2.new(28, 13),
			territory.Accent,
			CREAM
		)
	elseif use == "Apartments" then
		local board = Vector3.new(built.DoorX, 13.4, front)
		sign(site, name, board, Vector2.new(11, 1.8), CHARCOAL, CREAM)
	else
		local board = Vector3.new(0, 16.4, front)
		local size = Vector2.new(math.min(site.Width * 0.5, 30), 2.8)
		sign(site, name, board, size, territory.Accent, CREAM)
	end
end

local function buildCourt(site: Site, x: number, color: Color3)
	const WIDTH, LENGTH = 50, 92
	local function paint(center: Vector3, width: number, length: number, shade: Color3)
		local part = box(
			site,
			"CourtPaint",
			center + Vector3.new(x, 0, 0),
			Vector3.new(width, 0.1, length),
			shade,
			Enum.Material.Concrete
		)
		part.CanCollide = false
		part.CastShadow = false
	end
	paint(Vector3.yAxis * 0.05, WIDTH + 10, LENGTH + 10, color:Lerp(CHARCOAL, 0.45))
	paint(Vector3.yAxis * 0.1, WIDTH, LENGTH, color)
	for _, side in { -1, 1 } do
		paint(Vector3.new(side * WIDTH / 2, 0.14, 0), 0.5, LENGTH, LINE)
		paint(Vector3.new(0, 0.14, side * LENGTH / 2), WIDTH, 0.5, LINE)
		paint(Vector3.new(0, 0.12, side * (LENGTH / 2 - 9.5)), 16, 19, color:Lerp(LINE, 0.35))
		paint(Vector3.new(0, 0.15, side * (LENGTH / 2 - 19)), 16, 0.5, LINE)
		put(site, "Hoop", x, side * (LENGTH / 2 + 1), if side == 1 then 0 else 180)
		for row = -1, 1 do
			put(site, "WoodBench", x + side * (WIDTH / 2 + 7), row * 14, side * 90)
		end
	end
	paint(Vector3.yAxis * 0.14, WIDTH, 0.5, LINE)
	local circle = WorldArchitecture.cylinder(
		site,
		"CourtPaint",
		Vector3.new(x, 0.08, 0),
		0.12,
		13,
		color:Lerp(LINE, 0.35)
	)
	circle.CanCollide = false
	circle.CastShadow = false
end

-- Two painted courts in a fenced yard, with trees and tables around the edge.
local function buildCourts(site: Site, field: WorldTerrain.Field, random: Random)
	const FENCE, OPENING = 15, 24
	local width, depth = site.Width, site.Depth
	local yard = table.clone(site)
	yard.Gap = 0
	WorldArchitecture.grounds(yard)
	-- The street is a way off, so a tree-lined walk leads in through the grass.
	WorldArchitecture.frontWalk(site, 0, 14, PAVING)
	for distance = 14, site.Gap - 14, 24 do
		for _, side in { -1, 1 } do
			for _, reach in { 14, 44 } do
				local x = side * (reach + random:NextNumber(0, 8))
				local spot = site.Frame * Vector3.new(x, 0, -depth / 2 - distance)
				local foot = Vector3.new(spot.X, field.GetHeight(spot.X, spot.Z), spot.Z)
				local tree = if reach == 14 then "StreetTree" else "ShadeTree"
				WorldPlants.plant(tree, foot, random:NextNumber(0.9, 1.2), random, site.Model)
			end
		end
	end
	box(
		site,
		"CourtYard",
		Vector3.new(0, 0.02, 0),
		Vector3.new(width, 0.1, depth),
		Color3.fromRGB(96, 98, 100),
		Enum.Material.Asphalt
	)
	buildCourt(site, -width * 0.2, Color3.fromRGB(196, 92, 52))
	buildCourt(site, width * 0.2, Color3.fromRGB(46, 112, 128))
	for _, side in { -1, 1 } do
		for index = 0, width // FENCE - 1 do
			local x = (index - (width // FENCE - 1) / 2) * FENCE
			if math.abs(x) > OPENING / 2 then
				put(site, "IronFence", x, side * (depth / 2 - 1), 0)
			end
		end
		for index = 0, depth // FENCE - 1 do
			local z = (index - (depth // FENCE - 1) / 2) * FENCE
			if math.abs(z) > OPENING / 2 then
				put(site, "IronFence", side * (width / 2 - 1), z, 90)
			end
		end
		for index = -3, 3 do
			local spot = Vector3.new(index * width / 7.5, 0, side * (depth / 2 - 12))
			if index % 2 == 0 and index ~= 0 then
				put(site, "PicnicTable", spot.X, spot.Z, 0)
			elseif index ~= 0 then
				local scale = random:NextNumber(0.9, 1.2)
				WorldPlants.plant("ShadeTree", site.Frame * spot, scale, random, site.Model)
			end
		end
	end
	put(site, "HotdogStand", 0, depth / 2 - 14, 0)
	put(site, "TrashCan", 6, depth / 2 - 14, 0)
	for _, side in { -1, 1 } do
		put(site, "IronFencePost", side * 12, -depth / 2 + 1, 0)
		box(
			site,
			"GatePost",
			Vector3.new(side * 13, 7, -depth / 2 + 1),
			Vector3.new(1, 14, 1),
			CHARCOAL,
			Enum.Material.Metal
		)
	end
	local title = Vector3.new(0, 13, -depth / 2 + 1)
	sign(site, "Southside Courts", title, Vector2.new(25, 3), Color3.fromRGB(224, 122, 38), CREAM)
end

local function getDistrictName(point: Vector3): string?
	local district = WorldLayout.getDistrictAt(Vector2.new(point.X, point.Z))
	return if district then district.Name else nil
end

local function isSignSpot(network: WorldRoads.Network, foot: Vector3, reach: Vector3): boolean
	for _, post in { foot - reach, foot, foot + reach } do
		-- The distance is measured from the back of the sidewalk.
		local distance, _, _, road = WorldRoads.getRoad(network, Vector2.new(post.X, post.Z))
		if road and distance + road.Walk < 0.5 then
			return false
		end
	end
	return WorldStreetscape.isEmpty(foot + Vector3.yAxis * 5.5, Vector3.new(11, 9, 11))
end

-- A sign on both sides of every street where one territory gives way to the next.
local function buildBoundarySigns(network: WorldRoads.Network, parent: Instance)
	const BOARD = Vector2.new(9, 3)
	const POST_REACH = BOARD.X / 2 + 1.2
	const TRIES = 10
	for _, road in network.Roads do
		if road.Class ~= "Arterial" and road.Class ~= "Local" then
			continue
		end
		for index = 2, #road.Points do
			local before, after = road.Points[index - 1], road.Points[index]
			local from = getTerritory(Vector2.new(before.X, before.Z))
			local to = getTerritory(Vector2.new(after.X, after.Z))
			if from == to or getDistrictName(after) ~= DISTRICT then
				continue
			end
			local ahead = ((after - before) * Vector3.new(1, 0, 1)).Unit
			for _, side in { -1, 1 } do
				-- Traffic keeps right, so each sign faces the drivers going in.
				local right = Vector3.new(-ahead.Z, 0, ahead.X) * side
				local entering = if side == 1 then to else from
				local foot = after + right * (road.Half + 7) + Vector3.yAxis * 0.6
				local tries = 0
				while tries < TRIES and not isSignSpot(network, foot, right * POST_REACH) do
					foot += ahead * side * 6
					tries += 1
				end
				if tries == TRIES then
					continue
				end
				local model = Instance.new("Model")
				model.Name = "TerritorySign"
				local site: Site = {
					Frame = CFrame.lookAlong(foot, -ahead * side),
					Width = BOARD.X,
					Depth = 1,
					Base = 1,
					Gap = 0,
					Walk = 0,
					WalkDrop = 0,
					Model = model,
				}
				for _, end_ in { -1, 1 } do
					local x = end_ * POST_REACH
					local top = site.Frame * Vector3.new(x, 4, 0)
					local hit = workspace:Raycast(top, Vector3.yAxis * -12)
					local height = if hit then hit.Position.Y - site.Frame.Y else 0
					put(site, "IronFencePost", x, 0, 0, height - 0.12)
				end
				local board = Vector3.new(0, 7, 0)
				sign(site, entering.Label, board, BOARD, entering.Accent, CREAM)
				model:SetAttribute("Territory", entering.Name)
				model.Parent = parent
			end
		end
	end
end

local function createFolder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

--[[
	Replaces Southside's plain blocks and the courts' block. Run after the city
	massing and landmarks are built.
]]
function Module.buildAsync(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	districts: Instance,
	landmarks: Instance,
	parking: Instance
)
	local folder = districts:FindFirstChild(DISTRICT)
	if not folder then
		error("The city massing has no Southside")
	end
	local random = Random.new(SEED)
	local courts = WorldSites.takeLandmark(field, network, landmarks, "SouthsideCourts")
	buildCourts(courts, field, random)
	WorldSites.finish(courts, "SOU-L1", "SportsCourts", false, landmarks)

	local markers = createFolder("Territories", folder)
	local lots = WorldSites.takeLots(folder, Vector2.new(-3000, 0), 1700)
	local number = 0
	local nameCounts: { [string]: number? } = {}
	for _, territory in Module.Territories do
		local owned = {}
		local headquarters: WorldSites.Lot? = nil
		for _, lot in lots do
			local position = Vector2.new(lot.Position.X, lot.Position.Z)
			if getTerritory(position) ~= territory then
				continue
			end
			table.insert(owned, lot)
			-- The biggest lot near the center makes the best headquarters.
			local isCentral = (position - territory.Center).Magnitude < 300
			local area = lot.Size.X * lot.Size.Z
			if
				isCentral
				and (not headquarters or area > headquarters.Size.X * headquarters.Size.Z)
			then
				headquarters = lot
			end
		end
		local marker = Instance.new("Configuration")
		marker.Name = territory.Name
		marker:SetAttribute("Label", territory.Label)
		marker:SetAttribute("Center", territory.Center)
		marker:SetAttribute("Accent", territory.Accent)
		marker.Parent = markers
		for index, lot in owned do
			number += 1
			local id = string.format("SOU-%03d", number)
			local use: Use = territory.Uses[(index - 1) % #territory.Uses + 1]
			-- One hall serves the whole district.
			if use == "CommunityHall" and nameCounts[use] then
				use = "Books"
			end
			if lot == headquarters then
				use = "Headquarters"
				marker:SetAttribute("HeadquartersId", id)
			end
			local count = (nameCounts[use] or 0) + 1
			nameCounts[use] = count
			local name = territory.Headquarters
			if use ~= "Headquarters" then
				name = NAMES[use][(count - 1) % #NAMES[use] + 1]
			end
			local site = WorldSites.createLotSite(field, network, lot, name)
			buildLot(site, lot.Size.Y, territory, use, name, index, random)
			site.Model:SetAttribute("Territory", territory.Name)
			site.Model:SetAttribute("IsHeadquarters", use == "Headquarters")
			WorldSites.finish(site, id, use, true, folder)
			task.wait()
		end
	end
	WorldCommercial.fillParking(parking, DISTRICT, random, WorldProps.cityCar)
	WorldStreetscape.buildPowerLines(network, DISTRICT, createFolder("PowerLines", folder))
	WorldStreetscape.build(network, DISTRICT, SEED, createFolder("Streetscape", folder))
	buildBoundarySigns(network, createFolder("TerritorySigns", folder))
	local infill = createFolder("Infill", folder)
	WorldInfill.build(field, network, DISTRICT, SEED, infill, {
		ParkCar = WorldProps.cityCar,
		AvoidsYards = true,
	})
end

return Module

--!strict

const WorldArchitecture = require("./WorldArchitecture")
const WorldInfill = require("./WorldInfill")
const WorldLayout = require("./WorldLayout")
const WorldMall = require("./WorldMall")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")
const WorldSites = require("./WorldSites")
const WorldStreetscape = require("./WorldStreetscape")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site
type Style = {
	Wall: Color3,
	Material: Enum.Material,
	Trim: Color3,
	Awning: Color3,
	WindowWidth: number,
	HasStripes: boolean?,
}
type Shop = { Use: string, Name: string, Signs: { string } }

local Module = {}

const DISTRICT = "CommercialDistrict"
const SEED = 606
const SHOP_HEIGHT = 18
const FLOOR = WorldArchitecture.FloorHeight

const WHITE = Color3.fromRGB(240, 238, 232)
const CREAM = Color3.fromRGB(250, 244, 228)
const DARK_METAL = Color3.fromRGB(52, 56, 60)
const STEEL = Color3.fromRGB(160, 166, 170)
const YELLOW = Color3.fromRGB(236, 186, 54)
const WINDOW = Color3.fromRGB(74, 104, 124)
const ASPHALT = Color3.fromRGB(72, 74, 78)

const STYLES: { Style } = {
	{
		Wall = Color3.fromRGB(156, 84, 66),
		Material = Enum.Material.Brick,
		Trim = CREAM,
		Awning = Color3.fromRGB(40, 92, 74),
		WindowWidth = 6,
	},
	{
		Wall = Color3.fromRGB(240, 196, 158),
		Material = Enum.Material.Concrete,
		Trim = WHITE,
		Awning = Color3.fromRGB(190, 74, 58),
		WindowWidth = 7,
	},
	{
		Wall = Color3.fromRGB(168, 216, 204),
		Material = Enum.Material.SmoothPlastic,
		Trim = WHITE,
		Awning = Color3.fromRGB(232, 120, 132),
		WindowWidth = 9,
		HasStripes = true,
	},
	{
		Wall = Color3.fromRGB(222, 206, 176),
		Material = Enum.Material.Limestone,
		Trim = Color3.fromRGB(120, 98, 76),
		Awning = Color3.fromRGB(44, 66, 110),
		WindowWidth = 6,
	},
	{
		Wall = Color3.fromRGB(236, 236, 232),
		Material = Enum.Material.Concrete,
		Trim = DARK_METAL,
		Awning = Color3.fromRGB(214, 150, 48),
		WindowWidth = 11,
	},
	{
		Wall = Color3.fromRGB(236, 160, 166),
		Material = Enum.Material.SmoothPlastic,
		Trim = WHITE,
		Awning = Color3.fromRGB(58, 142, 148),
		WindowWidth = 8,
		HasStripes = true,
	},
	{
		Wall = Color3.fromRGB(94, 78, 72),
		Material = Enum.Material.Brick,
		Trim = Color3.fromRGB(214, 180, 104),
		Awning = Color3.fromRGB(128, 34, 44),
		WindowWidth = 7,
	},
}

-- Shops for the lots, from the one nearest the mall outward.
const SHOPS: { Shop } = {
	{ Use = "Cinema", Name = "The Starlite", Signs = {} },
	{ Use = "Clothing", Name = "Coastline Clothing", Signs = { "Women", "Men" } },
	{ Use = "Restaurant", Name = "Mango Tree Kitchen", Signs = { "Lunch", "Dinner" } },
	{ Use = "Jewelry", Name = "Aurelia Jewelers", Signs = { "Diamonds", "Watches" } },
	{ Use = "Electronics", Name = "Circuit House", Signs = { "Phones", "Gaming" } },
	{ Use = "Dealership", Name = "Bayline Motors", Signs = {} },
	{ Use = "Market", Name = "Fresh Harbor Market", Signs = { "Produce", "Bakery" } },
	{ Use = "GasStation", Name = "Sunray Fuel", Signs = {} },
	{ Use = "Restaurant", Name = "Tony's Slice House", Signs = { "Pizza", "Takeout" } },
	{ Use = "Clothing", Name = "Thread & Tide", Signs = { "Shoes", "Denim" } },
	{ Use = "Arcade", Name = "Pixel Palace Arcade", Signs = { "Games", "Prizes" } },
	{ Use = "Furniture", Name = "Driftwood Home", Signs = { "Sofas", "Bedroom" } },
	{ Use = "Convenience", Name = "Corner Stop", Signs = { "Snacks", "Open 24 Hours" } },
	{ Use = "Restaurant", Name = "Jade Garden", Signs = { "Noodles", "Tea" } },
	{ Use = "Clothing", Name = "Kickflip Sneakers", Signs = { "Sneakers", "Skate" } },
	{ Use = "Jewelry", Name = "Pearl & Stone", Signs = { "Rings", "Repairs" } },
	{ Use = "GasStation", Name = "Palmway Gas", Signs = {} },
	{ Use = "Dealership", Name = "Coastal Auto Gallery", Signs = {} },
	{ Use = "Market", Name = "Mercado del Sol", Signs = { "Fruit", "Meat" } },
	{ Use = "Nightclub", Name = "Club Mirage", Signs = { "Dance", "VIP" } },
	{ Use = "Restaurant", Name = "Big Al's Burgers", Signs = { "Burgers", "Shakes" } },
	{ Use = "Electronics", Name = "Vinyl Bay Records", Signs = { "Records", "Audio" } },
	{ Use = "Convenience", Name = "Quick Cart", Signs = { "Drinks", "Lotto" } },
	{ Use = "Clothing", Name = "Second Wave Thrift", Signs = { "Vintage", "Kids" } },
	{ Use = "Gym", Name = "Ironworks Gym", Signs = { "Weights", "Boxing" } },
	{ Use = "Restaurant", Name = "La Palma Taqueria", Signs = { "Tacos", "Cantina" } },
	{ Use = "Furniture", Name = "Bay Hardware", Signs = { "Tools", "Paint" } },
	{ Use = "GasStation", Name = "Sunray Fuel West", Signs = {} },
	{ Use = "Clothing", Name = "Maison Rivera", Signs = { "Suits", "Dresses" } },
	{ Use = "Market", Name = "Bayside Grocery", Signs = { "Deli", "Pharmacy" } },
	{ Use = "Restaurant", Name = "The Waffle Counter", Signs = { "Breakfast", "Coffee" } },
	{ Use = "Electronics", Name = "FixIt Phones", Signs = { "Repairs", "Cases" } },
	{ Use = "Convenience", Name = "Sunset Mini Mart", Signs = { "Ice", "ATM" } },
	{ Use = "Clothing", Name = "Harbor Outfitters", Signs = { "Surf", "Outdoors" } },
	{ Use = "Furniture", Name = "Room & Reef", Signs = { "Lighting", "Decor" } },
}

const FITTINGS = {
	Jewelry = { "Display_Case_Wide" },
	Market = { "Metal Shelf", "Metal Shelf", "PastryCase" },
	Convenience = { "Metal Shelf" },
	Electronics = { "Metal Shelf", "Display_Case_Wide" },
	Furniture = { "Couch_Double", "ArmChair", "Furniture_CoffeeTable", "Furniture_Study_Desk" },
} :: { [string]: { string }? }

local box = WorldArchitecture.box
local cylinder = WorldArchitecture.cylinder
local sign = WorldArchitecture.sign

-- A part of a site with its own middle and size, sharing the site's model.
local function carve(site: Site, x: number, z: number, width: number, depth: number): Site
	local part = table.clone(site)
	part.Frame = site.Frame * CFrame.new(x, 0, z)
	part.Width = width
	part.Depth = depth
	return part
end

local function decorate(part: BasePart)
	part.CanCollide = false
	part.CastShadow = false
end

local function buildCounter(site: Site, center: Vector3, width: number, color: Color3)
	box(site, "Counter", center + Vector3.yAxis * 1.6, Vector3.new(width, 3.2, 3), color)
	box(
		site,
		"CounterTop",
		center + Vector3.yAxis * 3.35,
		Vector3.new(width + 0.6, 0.3, 3.6),
		WHITE,
		Enum.Material.Marble
	)
	box(
		site,
		"Till",
		center + Vector3.new(width * 0.25, 4.2, 0),
		Vector3.new(1.6, 1.4, 1.2),
		DARK_METAL
	)
end

local function buildClothesRack(site: Site, center: Vector3, random: Random)
	const LENGTH = 8
	for _, side in { -1, 1 } do
		local foot = center + Vector3.new(side * LENGTH / 2, 2.6, 0)
		box(site, "RackLeg", foot, Vector3.new(0.3, 5.2, 1.6), STEEL, Enum.Material.Metal)
	end
	local rail = Vector3.new(LENGTH, 0.3, 0.3)
	box(site, "RackRail", center + Vector3.yAxis * 5.1, rail, STEEL, Enum.Material.Metal)
	for index = -3, 3 do
		local cloth = box(
			site,
			"Clothes",
			center + Vector3.new(index * 1.05, 3.4, 0),
			Vector3.new(0.5, random:NextNumber(2.6, 3.4), 1.8),
			Color3.fromHSV(random:NextNumber(), 0.45, random:NextNumber(0.45, 0.95)),
			Enum.Material.Fabric
		)
		decorate(cloth)
	end
end

local function buildCabinet(site: Site, center: Vector3, random: Random)
	local color = Color3.fromHSV(random:NextNumber(), 0.75, 0.7)
	box(site, "ArcadeCabinet", center + Vector3.yAxis * 3.4, Vector3.new(3, 6.8, 3), color)
	local screen = box(
		site,
		"ArcadeScreen",
		center + Vector3.new(0, 4.6, -1.55),
		Vector3.new(2.3, 1.9, 0.15),
		Color3.fromHSV(random:NextNumber(), 0.5, 1),
		Enum.Material.Neon
	)
	decorate(screen)
end

local function buildWeights(site: Site, center: Vector3)
	box(
		site,
		"WeightBench",
		center + Vector3.yAxis * 1.3,
		Vector3.new(2, 0.7, 6),
		Color3.fromRGB(150, 30, 34)
	)
	box(site, "BenchLeg", center + Vector3.yAxis * 0.5, Vector3.new(1.4, 1, 5), DARK_METAL)
	local bar = Vector3.new(8, 0.25, 0.25)
	box(site, "Bar", center + Vector3.new(0, 4, 1.8), bar, STEEL, Enum.Material.Metal)
	for _, side in { -1, 1 } do
		box(
			site,
			"BarStand",
			center + Vector3.new(side * 1.7, 2, 1.8),
			Vector3.new(0.3, 4, 0.3),
			STEEL
		)
		local plate =
			cylinder(site, "Plate", center + Vector3.new(side * 3.4, 4, 1.8), 0.6, 2.8, DARK_METAL)
		plate.CFrame *= CFrame.Angles(0, 0, math.pi / 2)
	end
end

-- Starter fittings, set out in rows with the way in kept clear.
local function furnish(site: Site, use: string, accent: Color3, random: Random)
	const AISLE, ROW_GAP, MARGIN = 9, 15, 7
	local reach = site.Width / 2 - MARGIN
	local fittings = FITTINGS[use]
	local count = 0
	local rowEnd = math.min(site.Depth / 2 - 16, -site.Depth / 2 + 9 + ROW_GAP * 2)
	for z = -site.Depth / 2 + 9, rowEnd, ROW_GAP do
		for x = AISLE + 1, reach, 12 do
			for _, side in { -1, 1 } do
				local center = Vector3.new(side * x, 0, z)
				count += 1
				if use == "Clothing" then
					buildClothesRack(site, center, random)
				elseif use == "Restaurant" then
					WorldArchitecture.diningTable(site, center)
				elseif use == "Arcade" then
					buildCabinet(site, center, random)
				elseif use == "Gym" then
					buildWeights(site, center)
				elseif use == "Nightclub" then
					local tile = box(
						site,
						"DanceTile",
						center + Vector3.yAxis * 0.1,
						Vector3.new(10, 0.2, 10),
						Color3.fromHSV(random:NextNumber(), 0.7, 1),
						Enum.Material.Neon
					)
					tile.CastShadow = false
				elseif fittings then
					local name = fittings[count % #fittings + 1]
					WorldProps.place(name, site.Frame * CFrame.new(center), site.Model)
				end
			end
		end
	end
	buildCounter(site, Vector3.new(0, 0, site.Depth / 2 - 9), site.Width * 0.4, accent)
end

local function buildWindow(site: Site, cframe: CFrame, width: number, height: number, trim: Color3)
	local frame =
		box(site, "WindowFrame", Vector3.zero, Vector3.new(width + 1, height + 1, 0.6), trim)
	frame.CFrame = site.Frame * cframe
	local pane = box(
		site,
		"Window",
		Vector3.zero,
		Vector3.new(width, height, 0.9),
		WINDOW,
		Enum.Material.Glass
	)
	pane.Reflectance = 0.15
	pane.CFrame = site.Frame * cframe
end

-- The floors above a shop: a solid wall with framed windows on three sides.
local function buildUpperFloors(site: Site, style: Style, floors: number): number
	const WINDOW_HEIGHT = 7
	local width, depth = site.Width, site.Depth
	local top = SHOP_HEIGHT + floors * FLOOR
	box(
		site,
		"UpperWall",
		Vector3.new(0, (SHOP_HEIGHT + top) / 2, 0),
		Vector3.new(width - 0.6, top - SHOP_HEIGHT, depth - 0.6),
		style.Wall,
		style.Material
	)
	local columns = math.max(math.floor(width / (style.WindowWidth + 6)), 2)
	local rows = math.max(math.floor(depth / (style.WindowWidth + 10)), 2)
	for floor = 1, floors do
		local y = SHOP_HEIGHT + (floor - 1) * FLOOR + 8
		for column = 1, columns do
			local x = ((column - 0.5) / columns - 0.5) * width
			buildWindow(
				site,
				CFrame.new(x, y, -depth / 2 + 0.2),
				style.WindowWidth,
				WINDOW_HEIGHT,
				style.Trim
			)
		end
		for row = 1, rows do
			local z = ((row - 0.5) / rows - 0.5) * depth
			for _, side in { -1, 1 } do
				buildWindow(
					site,
					CFrame.new(side * (width / 2 - 0.2), y, z) * CFrame.Angles(0, math.pi / 2, 0),
					style.WindowWidth,
					WINDOW_HEIGHT,
					style.Trim
				)
			end
		end
		if style.HasStripes then
			box(
				site,
				"Stripe",
				Vector3.new(0, y + 4.6, 0),
				Vector3.new(width + 0.8, 0.7, depth + 0.8),
				style.Trim
			)
		end
	end
	box(
		site,
		"Cornice",
		Vector3.new(0, top + 0.5, 0),
		Vector3.new(width + 2, 1.4, depth + 2),
		style.Trim
	)
	return top + 1.2
end

local function buildStore(site: Site, shop: Shop, style: Style, floors: number, random: Random)
	local width, depth = site.Width, site.Depth
	WorldArchitecture.groundFloor(site, {
		Width = width,
		Depth = depth,
		Height = SHOP_HEIGHT,
		Trim = style.Wall,
		TrimMaterial = style.Material,
		Shops = shop.Signs,
		Awning = style.Awning,
		IsHollow = true,
	})
	local top = SHOP_HEIGHT
	if floors > 0 then
		top = buildUpperFloors(site, style, floors)
	end
	WorldArchitecture.roof(site, Vector3.yAxis * top, width, depth, style.Trim)
	-- A tall name board at the roofline, and a smaller one over the door.
	local board = Vector2.new(math.min(width * 0.8, 46), 7)
	sign(site, shop.Name, Vector3.new(0, top + 5, -depth / 2 - 0.3), board, style.Awning, CREAM)
	for _, side in { -1, 1 } do
		box(
			site,
			"SignPost",
			Vector3.new(side * board.X * 0.35, top + 2.5, -depth / 2 + 0.4),
			Vector3.new(0.8, 6, 0.8),
			DARK_METAL
		)
	end
	if floors > 0 then
		local small = Vector2.new(math.min(width * 0.6, 30), 3)
		local over = Vector3.new(0, SHOP_HEIGHT + 1.8, -depth / 2 - 0.3)
		sign(site, shop.Name, over, small, style.Awning, CREAM)
	end
	furnish(site, shop.Use, style.Awning, random)

	if shop.Use == "Restaurant" and site.Gap > 14 then
		for _, x in { -0.34, 0.34 } do
			local spot = Vector3.new(width * x, 0, -depth / 2 - 8)
			WorldArchitecture.patioTable(site, spot, style.Awning)
		end
	elseif shop.Use == "Convenience" or shop.Use == "Market" then
		-- An ice box and a drinks machine beside the door.
		for side, color in { [-1] = WHITE, [1] = Color3.fromRGB(178, 34, 40) } do
			local spot = Vector3.new(side * (width / 2 - 5), 3.4, -depth / 2 - 1.8)
			box(site, "VendingMachine", spot, Vector3.new(4, 6.8, 2.8), color)
			local glow = box(
				site,
				"VendingPanel",
				spot + Vector3.new(0, 0.6, -1.45),
				Vector3.new(3, 4, 0.1),
				Color3.fromRGB(210, 236, 250),
				Enum.Material.Neon
			)
			decorate(glow)
		end
	end
end

local function buildCinema(site: Site, name: string, accent: Color3, random: Random)
	const TOP = 50
	const RED = Color3.fromRGB(150, 28, 40)
	const BULB = Color3.fromRGB(255, 226, 150)
	local width, depth = site.Width, site.Depth
	local front = -depth / 2
	WorldArchitecture.groundFloor(site, {
		Width = width,
		Depth = depth,
		Height = SHOP_HEIGHT,
		Trim = Color3.fromRGB(226, 210, 184),
		TrimMaterial = Enum.Material.Limestone,
		IsHollow = true,
	})
	box(
		site,
		"Auditorium",
		Vector3.new(0, (SHOP_HEIGHT + TOP) / 2, 0),
		Vector3.new(width - 0.6, TOP - SHOP_HEIGHT, depth - 0.6),
		Color3.fromRGB(226, 210, 184),
		Enum.Material.Limestone
	)
	for index = -3, 3 do
		box(
			site,
			"Rib",
			Vector3.new(index * width / 7.5, (SHOP_HEIGHT + TOP) / 2 + 2, front - 0.4),
			Vector3.new(1.6, TOP - SHOP_HEIGHT + 4, 1.4),
			RED
		)
	end
	WorldArchitecture.roof(site, Vector3.yAxis * TOP, width, depth, RED)

	-- The marquee over the doors, edged in bulbs, and the tower above it.
	local marquee = Vector3.new(width * 0.7, 6, 11)
	box(site, "Marquee", Vector3.new(0, SHOP_HEIGHT + 2, front - 5), marquee, RED)
	for _, y in { -3.1, 3.1 } do
		local bulbs = box(
			site,
			"MarqueeBulbs",
			Vector3.new(0, SHOP_HEIGHT + 2 + y, front - 5),
			Vector3.new(marquee.X + 0.6, 0.5, marquee.Z + 0.6),
			BULB,
			Enum.Material.Neon
		)
		decorate(bulbs)
	end
	local board = Vector2.new(marquee.X - 3, 5)
	local boardAt = Vector3.new(0, SHOP_HEIGHT + 2, front - 10.7)
	sign(site, "Midnight Harbor  •  The Long Tide", boardAt, board, CREAM, DARK_METAL)
	box(
		site,
		"SignTower",
		Vector3.new(0, TOP - 2, front - 1.6),
		Vector3.new(width * 0.55, 20, 3),
		RED
	)
	local title = Vector3.new(0, TOP - 1, front - 3.4)
	sign(site, name, title, Vector2.new(width * 0.5, 13), DARK_METAL, BULB)
	for index = 0, 3 do
		local x = (index - 1.5) * width / 5
		local seat = Vector3.new(x, 1.5, depth * 0.1)
		box(site, "Seats", seat, Vector3.new(width / 6, 3, 2.4), RED, Enum.Material.Fabric)
	end
	buildCounter(site, Vector3.new(-width * 0.25, 0, -depth * 0.15), width * 0.3, accent)
	buildCounter(site, Vector3.new(0, 0, depth / 2 - 9), width * 0.4, accent)
	buildCabinet(site, Vector3.new(width / 2 - 6, 0, -depth * 0.2), random)
end

local function buildPriceSign(site: Site, center: Vector3, name: string, color: Color3)
	box(site, "PricePole", center + Vector3.yAxis * 16, Vector3.new(1.6, 32, 1.6), DARK_METAL)
	sign(site, name, center + Vector3.new(0, 32, -1), Vector2.new(16, 6), color, CREAM)
	local prices = Vector2.new(16, 8)
	local at = center + Vector3.new(0, 24.8, -1)
	sign(site, "Regular 2.89", at, prices, DARK_METAL, Color3.fromRGB(255, 214, 90))
end

local function buildGasStation(site: Site, name: string, accent: Color3, random: Random)
	const CANOPY_HEIGHT = 17
	const STORE_SHARE = 0.42
	local width, depth = site.Width, site.Depth
	local storeDepth = depth * STORE_SHARE
	local store = carve(site, 0, (depth - storeDepth) / 2, width, storeDepth)
	WorldArchitecture.groundFloor(store, {
		Width = width,
		Depth = storeDepth,
		Height = 16,
		Trim = WHITE,
		Shops = { "Snacks", "Coffee" },
		Awning = accent,
		IsHollow = true,
	})
	WorldArchitecture.roof(store, Vector3.yAxis * 16, width, storeDepth, accent)
	furnish(store, "Convenience", accent, random)

	-- Pumps under a canopy, with room to drive past on both sides.
	local yardMiddle = -depth / 2 + (depth - storeDepth) / 2 - 2
	local canopyWidth, canopyDepth = width - 6, math.min(depth - storeDepth - 6, 34)
	local canopy = Vector3.new(0, CANOPY_HEIGHT + 1.2, yardMiddle)
	box(site, "PumpCanopy", canopy, Vector3.new(canopyWidth, 2.4, canopyDepth), WHITE)
	box(site, "CanopyBand", canopy, Vector3.new(canopyWidth + 0.4, 1.2, canopyDepth + 0.4), accent)
	local glow = box(
		site,
		"CanopyLight",
		canopy - Vector3.yAxis * 1.3,
		Vector3.new(canopyWidth * 0.7, 0.2, canopyDepth * 0.4),
		Color3.fromRGB(255, 250, 236),
		Enum.Material.Neon
	)
	decorate(glow)
	local title = Vector3.new(0, CANOPY_HEIGHT + 1.2, yardMiddle - canopyDepth / 2 - 0.5)
	sign(site, name, title, Vector2.new(22, 2.2), accent, CREAM)
	for _, side in { -1, 1 } do
		local island = Vector3.new(side * canopyWidth * 0.27, 0, yardMiddle)
		box(
			site,
			"PumpIsland",
			island + Vector3.yAxis * 0.3,
			Vector3.new(4, 0.6, 18),
			Color3.fromRGB(200, 198, 190),
			Enum.Material.Concrete
		)
		box(
			site,
			"CanopyPost",
			island + Vector3.yAxis * CANOPY_HEIGHT / 2,
			Vector3.new(1.4, CANOPY_HEIGHT, 1.4),
			WHITE
		)
		for _, z in { -5, 5 } do
			local pump = island + Vector3.new(0, 3.6, z)
			box(site, "Pump", pump, Vector3.new(2.2, 6, 3), accent)
			box(site, "PumpTop", pump + Vector3.yAxis * 3.3, Vector3.new(2.6, 0.8, 3.4), WHITE)
			local screen = pump + Vector3.yAxis * 1.4
			decorate(
				box(
					site,
					"PumpScreen",
					screen,
					Vector3.new(2.4, 1.3, 1.8),
					Color3.fromRGB(190, 226, 210)
				)
			)
		end
		for _, z in { -10, 10 } do
			local post = island + Vector3.new(0, 1.8, z)
			cylinder(site, "Bollard", post, 3.6, 0.8, YELLOW)
		end
	end
	buildPriceSign(site, Vector3.new(-width / 2 + 3, 0, -depth / 2 + 3), name, accent)
end

local function buildDealership(site: Site, name: string, accent: Color3, random: Random)
	const TOP = 26
	const CAR_SPACING = 13
	local width, depth = site.Width, site.Depth
	local hallDepth = depth * 0.52
	local hall = carve(site, 0, (depth - hallDepth) / 2, width, hallDepth)
	WorldArchitecture.groundFloor(hall, {
		Width = width,
		Depth = hallDepth,
		Height = 22,
		Trim = WHITE,
		TrimMaterial = Enum.Material.Metal,
		IsHollow = true,
	})
	box(
		hall,
		"RoofBand",
		Vector3.new(0, (22 + TOP) / 2, 0),
		Vector3.new(width + 3, TOP - 22, hallDepth + 3),
		accent,
		Enum.Material.Metal
	)
	WorldArchitecture.roof(hall, Vector3.yAxis * TOP, width, hallDepth, WHITE)
	local title = Vector3.new(0, 24, -hallDepth / 2 - 1.9)
	sign(hall, name, title, Vector2.new(width * 0.7, 3.4), accent, CREAM)

	-- Two cars inside on low turntables, and a row on the forecourt.
	for _, side in { -1, 1 } do
		local spot = Vector3.new(side * width * 0.28, 0, 0)
		cylinder(hall, "Turntable", spot + Vector3.yAxis * 0.2, 0.4, 19, STEEL, Enum.Material.Metal)
		local turn = CFrame.Angles(0, side * 0.6, 0)
		WorldProps.car(
			hall.Frame * CFrame.new(spot + Vector3.yAxis * 0.4) * turn,
			random,
			site.Model
		)
	end
	buildCounter(hall, Vector3.new(0, 0, hallDepth / 2 - 8), width * 0.3, accent)
	local count = (width - 6) // CAR_SPACING
	local middle = (count + 1) / 2
	for index = 1, count do
		-- The middle space stays open as the walk to the door.
		if index == math.floor(middle) and count > 2 then
			continue
		end
		local spot = Vector3.new((index - middle) * CAR_SPACING, 0, -depth / 2 + 12)
		local turn = CFrame.Angles(0, -0.45, 0)
		WorldProps.car(site.Frame * CFrame.new(spot) * turn, random, site.Model)
	end
	for _, side in { -1, 1 } do
		local pole = Vector3.new(side * (width / 2 - 1.5), 11, -depth / 2 + 1.5)
		cylinder(site, "FlagPole", pole, 22, 0.5, WHITE, Enum.Material.Metal)
		local flag = box(
			site,
			"Flag",
			pole + Vector3.new(-side * 2.2, 7, 0),
			Vector3.new(4, 7, 0.2),
			accent,
			Enum.Material.Fabric
		)
		decorate(flag)
	end
end

-- The yard behind a building: a loading door, a dumpster, and stacked goods.
local function buildYard(site: Site, building: Site, yardDepth: number, random: Random)
	local yardMiddle = site.Depth / 2 - yardDepth / 2
	box(
		site,
		"ServiceYard",
		Vector3.new(0, -site.Base / 2 - 0.03, yardMiddle),
		Vector3.new(site.Width, site.Base, yardDepth),
		ASPHALT,
		Enum.Material.Asphalt
	)
	local wall = building.Depth / 2
	box(
		building,
		"LoadingDoor",
		Vector3.new(0, 6, wall + 0.3),
		Vector3.new(14, 12, 0.6),
		STEEL,
		Enum.Material.Metal
	)
	box(
		building,
		"LoadingLintel",
		Vector3.new(0, 12.6, wall + 0.6),
		Vector3.new(16, 1.2, 1.6),
		YELLOW
	)
	sign(
		building,
		"Loading",
		Vector3.new(0, 14.6, wall + 0.4),
		Vector2.new(10, 2.2),
		DARK_METAL,
		CREAM,
		true
	)
	for _, side in { -1, 1 } do
		cylinder(building, "Bollard", Vector3.new(side * 8.6, 1.8, wall + 2), 3.6, 0.8, YELLOW)
		local line = box(
			building,
			"LoadingLine",
			Vector3.new(side * 7.5, 0.03, wall + yardDepth / 2),
			Vector3.new(0.5, 0.1, yardDepth - 3),
			YELLOW
		)
		decorate(line)
	end
	local bin = Vector3.new(building.Width * 0.32, 0, wall + 4)
	const GREEN = Color3.fromRGB(44, 92, 66)
	box(
		building,
		"Dumpster",
		bin + Vector3.yAxis * 2.4,
		Vector3.new(9, 4.4, 5),
		GREEN,
		Enum.Material.Metal
	)
	box(building, "DumpsterLid", bin + Vector3.yAxis * 4.8, Vector3.new(9.4, 0.4, 5.4), DARK_METAL)
	for index = 0, random:NextInteger(1, 3) do
		local crate =
			Vector3.new(-building.Width * 0.34 + index % 2 * 4, 1.5 + index // 2 * 3, wall + 3)
		box(
			building,
			"Crate",
			crate,
			Vector3.new(3.4, 3, 3.4),
			Color3.fromRGB(172, 130, 84),
			Enum.Material.WoodPlanks
		)
	end
end

local function buildLot(site: Site, shop: Shop, index: number, random: Random)
	const LANE, YARD = 15, 18
	local style = STYLES[(index - 1) % #STYLES + 1]
	local side = if index % 2 == 0 then 1 else -1
	local width, depth = site.Width - LANE, site.Depth - YARD
	local building = carve(site, -side * LANE / 2, -YARD / 2, width, depth)
	local laneX = side * (site.Width - LANE) / 2
	-- The service lane runs down one side, from the street to the yard.
	box(
		site,
		"ServiceLane",
		Vector3.new(laneX, -site.Base / 2 - 0.03, -YARD / 2),
		Vector3.new(LANE, site.Base, depth),
		ASPHALT,
		Enum.Material.Asphalt
	)
	WorldArchitecture.driveway(site, laneX, LANE - 2)
	buildYard(site, building, YARD, random)

	if shop.Use == "GasStation" then
		local pad = table.clone(building)
		pad.Gap = 0
		WorldArchitecture.grounds(pad)
		WorldArchitecture.driveway(building, 0, width)
		buildGasStation(building, shop.Name, style.Awning, random)
		return
	end
	WorldArchitecture.grounds(building, random)
	if shop.Use == "Dealership" then
		buildDealership(building, shop.Name, style.Awning, random)
	elseif shop.Use == "Cinema" then
		buildCinema(building, shop.Name, style.Awning, random)
	else
		-- Busier, taller blocks close to the mall.
		local floors = index % 4
		if index <= 10 then
			floors += 1
		end
		buildStore(building, shop, style, floors, random)
	end
end

--[[
	A few parked cars in each of a district's public lots.
]]
function Module.fillParking(
	parking: Instance,
	districtName: string,
	random: Random,
	parkCar: typeof(WorldProps.car)
)
	const FIRST_STALL, STALL, STALL_DEPTH, CARS = 6, 11, 20, 5
	for _, lot in parking:GetChildren() do
		local surface = lot:FindFirstChild("Surface")
		if not surface or not surface:IsA("BasePart") then
			continue
		end
		local position = Vector2.new(surface.Position.X, surface.Position.Z)
		if not WorldLayout.isInDistrict(position, districtName) then
			continue
		end
		local size = surface.Size
		local stalls = {}
		for index = 0, (size.Z - FIRST_STALL * 2) // STALL - 1 do
			local along = -size.Z / 2 + FIRST_STALL + (index + 0.5) * STALL
			for _, side in { -1, 1 } do
				-- Clear of the way in, which is on one side or the other.
				if math.abs(along) > 18 then
					table.insert(
						stalls,
						Vector3.new(side * (size.X - STALL_DEPTH) / 2, size.Y / 2, along)
					)
				end
			end
		end
		random:Shuffle(stalls)
		for index = 1, math.min(CARS, #stalls) do
			local spot = stalls[index]
			local turn = CFrame.Angles(0, -math.sign(spot.X) * math.pi / 2, 0)
			parkCar(surface.CFrame * CFrame.new(spot) * turn, random, lot)
		end
	end
end

--[[
	Replaces the Commercial District's plain blocks and the mall's block with
	finished shops. Run after the city massing and landmarks are built.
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
		error("The city massing has no Commercial District")
	end
	local random = Random.new(SEED)
	local mall, mallHeight = WorldSites.takeLandmark(field, network, landmarks, "GrandMall")
	local center = Vector2.new(mall.Frame.X, mall.Frame.Z)
	for index, lot in WorldSites.takeLots(folder, center, 900) do
		local shop = SHOPS[(index - 1) % #SHOPS + 1]
		local site = WorldSites.createLotSite(field, network, lot, shop.Name)
		buildLot(site, shop, index, random)
		WorldSites.finish(site, string.format("COM-%02d", index), shop.Use, true, folder)
		task.wait()
	end
	WorldMall.build(mall, mallHeight, random)
	WorldSites.finish(mall, "COM-L1", "Mall", true, landmarks)
	Module.fillParking(parking, DISTRICT, random, WorldProps.car)

	local streetscape = Instance.new("Folder")
	streetscape.Name = "Streetscape"
	streetscape.Parent = folder
	WorldStreetscape.build(network, DISTRICT, SEED, streetscape)
	local infill = Instance.new("Folder")
	infill.Name = "Infill"
	infill.Parent = folder
	WorldInfill.build(field, network, DISTRICT, SEED, infill)
end

return Module

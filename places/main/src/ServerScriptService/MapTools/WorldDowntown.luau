--!strict

const WorldArchitecture = require("./WorldArchitecture")
const WorldInfill = require("./WorldInfill")
const WorldLayout = require("./WorldLayout")
const WorldPlants = require("./WorldPlants")
const WorldRoads = require("./WorldRoads")
const WorldSites = require("./WorldSites")
const WorldStreetscape = require("./WorldStreetscape")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site
type Use =
	"Office"
	| "Bank"
	| "BankTower"
	| "Hospital"
	| "Hotel"
	| "Residence"
	| "Garage"
	| "Restaurant"
	| "Transit"
	| "Plaza"

const DISTRICT = "FinancialDistrict"
const SEED = 505
const LOBBY = 18
const FLOOR = WorldArchitecture.FloorHeight

const WHITE = Color3.fromRGB(238, 238, 234)
const STONE = Color3.fromRGB(214, 202, 178)
const CONCRETE = Color3.fromRGB(186, 184, 178)
const BRONZE = Color3.fromRGB(104, 84, 66)
const DARK_METAL = Color3.fromRGB(52, 56, 60)
const GOLD = Color3.fromRGB(214, 180, 104)
const NAVY = Color3.fromRGB(28, 44, 84)
const CREAM = Color3.fromRGB(250, 244, 228)
const WATER = Color3.fromRGB(70, 170, 190)

const GLASSES = {
	Color3.fromRGB(84, 132, 168),
	Color3.fromRGB(58, 96, 128),
	Color3.fromRGB(96, 158, 170),
	Color3.fromRGB(72, 84, 104),
	Color3.fromRGB(110, 146, 180),
}

-- Uses for the lots, from the one nearest the Skyline Tower outward.
const PROGRAM = {
	"Plaza",
	"Office",
	"Bank",
	"Office",
	"Hotel",
	"Office",
	"Restaurant",
	"Office",
	"BankTower",
	"Residence",
	"Garage",
	"Office",
	"Office",
	"Transit",
	"Residence",
	"Hotel",
	"Office",
	"Bank",
	"Residence",
	"Office",
	"Restaurant",
	"Residence",
	"Office",
	"Garage",
	"Residence",
	"Office",
	"Hotel",
	"Residence",
	"Office",
	"Restaurant",
} :: { Use }
-- For any lots past the end of the program.
-- The office block with the widest ground floor is the city's hospital.
const HOSPITAL_LOT = 26
const OUTER_PROGRAM = { "Residence", "Office", "Residence", "Garage" } :: { Use }

const NAMES = {
	Office = {
		"Meridian Group",
		"Tidewater Capital",
		"Halcyon House",
		"Crestline Partners",
		"Bluewater Exchange",
		"Coral Point Center",
		"Northlight Media",
		"Sandbar Labs",
		"Pelican Mutual",
		"Trade Wind Plaza",
		"Baycrest Tower",
		"Lagoon Systems",
		"Keystone Harbor",
		"Windward House",
	},
	Bank = { "Solmare National Bank", "First Bay Bank" },
	BankTower = { "Harbor Trust Bank" },
	Hotel = { "The Alameda Hotel", "Hotel Marisol", "Grand Bayfront Hotel" },
	Residence = {
		"The Solana",
		"Pearl House",
		"Harborlight",
		"Palm Court",
		"Azure Residences",
		"Seabreeze Tower",
		"One Bayview",
		"The Coralline",
		"Vista Mar",
		"Skyline Lofts",
		"The Mirador",
		"Casa del Sol",
	},
	Garage = {
		"Center City Parking",
		"Bayfront Avenue Parking",
		"Bayside Parking",
		"Tower Street Parking",
	},
	Restaurant = { "The Copper Spoon", "Marisco Grill", "Lucia's Kitchen" },
	Transit = { "Downtown Transit Center" },
	Plaza = { "Skyline Plaza" },
} :: { [string]: { string } }

const SHOPS = {
	"Palmetto Coffee",
	"Bay Books",
	"Corner Deli",
	"Sun & Stem Florist",
	"Tailor & Co",
	"Daily Grind",
	"Harbor Optics",
	"City Pharmacy",
	"Juice Bar",
	"Paper Boat Gifts",
	"Noodle House",
	"Quick Print",
	"Salon Luz",
	"Bakery Nine",
	"Metro Market",
}
const AWNINGS = {
	Color3.fromRGB(176, 58, 54),
	Color3.fromRGB(40, 96, 90),
	Color3.fromRGB(44, 66, 110),
	Color3.fromRGB(206, 150, 62),
}

-- Uses whose ground floor is kept as an empty room for Build 14.
const RESERVED = {
	Bank = true,
	BankTower = true,
	Hospital = true,
	Hotel = true,
	Restaurant = true,
	Transit = true,
} :: { [string]: boolean? }

local box = WorldArchitecture.box
local cylinder = WorldArchitecture.cylinder
local sign = WorldArchitecture.sign
local shaft = WorldArchitecture.shaft
local roof = WorldArchitecture.roof
local groundFloor = WorldArchitecture.groundFloor

local function pick<T>(list: { T }, random: Random): T
	return list[random:NextInteger(1, #list)]
end

local function pickShops(random: Random): { string }
	local shops = table.clone(SHOPS)
	random:Shuffle(shops)
	return shops
end

local function buildSpire(site: Site, base: Vector3, height: number, width: number)
	box(
		site,
		"Spire",
		base + Vector3.yAxis * height * 0.25,
		Vector3.new(width, height / 2, width),
		WHITE
	)
	box(
		site,
		"Spire",
		base + Vector3.yAxis * height * 0.72,
		Vector3.new(width * 0.45, height * 0.56, width * 0.45),
		WHITE
	)
	local beacon = box(
		site,
		"Beacon",
		base + Vector3.yAxis * (height + 0.6),
		Vector3.one * 1.6,
		Color3.fromRGB(255, 70, 60),
		Enum.Material.Neon
	)
	beacon.CastShadow = false
end

local function buildCrownSigns(site: Site, name: string, y: number, width: number, depth: number)
	local size = Vector2.new(width * 0.72, 8)
	sign(site, name, Vector3.new(0, y, -depth / 2 - 0.3), size, NAVY, CREAM)
	sign(site, name, Vector3.new(0, y, depth / 2 + 0.3), size, NAVY, CREAM, true)
end

local function buildRoundTower(site: Site, name: string, height: number, glass: Color3)
	local diameter = math.min(site.Width, site.Depth) - 4
	local middle = (LOBBY + height) / 2
	local core = cylinder(
		site,
		"Glass",
		Vector3.new(0, middle, 0),
		height - LOBBY,
		diameter - 3,
		glass,
		Enum.Material.Glass
	)
	core.Reflectance = 0.12
	for y = LOBBY + 1, height, FLOOR do
		cylinder(site, "FloorBand", Vector3.new(0, y, 0), 2.2, diameter, WHITE)
	end
	const RIBS = 12
	for index = 1, RIBS do
		local angle = index / RIBS * 2 * math.pi
		local rib =
			box(site, "Fin", Vector3.new(0, middle, 0), Vector3.new(1.2, height - LOBBY, 2), WHITE)
		rib.CFrame *= CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, diameter / 2)
	end
	cylinder(site, "Crown", Vector3.new(0, height + 3, 0), 6, diameter * 0.78, WHITE)
	cylinder(site, "Crown", Vector3.new(0, height + 10, 0), 8, diameter * 0.5, glass)
	buildSpire(site, Vector3.new(0, height + 14, 0), 46, 3)
	sign(
		site,
		name,
		Vector3.new(0, LOBBY + 5, -site.Depth / 2 + 0.6),
		Vector2.new(site.Width * 0.6, 5),
		NAVY,
		CREAM
	)
end

local function buildOffice(
	site: Site,
	name: string,
	height: number,
	style: number,
	random: Random,
	isHollow: boolean
)
	local width, depth = site.Width, site.Depth
	local glass = GLASSES[(style * 2 + random:NextInteger(0, 1)) % #GLASSES + 1]
	local lobbyTrim = if style == 2 then CONCRETE elseif style == 4 then BRONZE else WHITE
	groundFloor(site, {
		Width = width,
		Depth = depth,
		Height = LOBBY,
		Trim = lobbyTrim,
		Shops = if isHollow then nil else pickShops(random),
		Awning = if style % 2 == 0 then pick(AWNINGS, random) else nil,
		IsHollow = isHollow,
	})
	if style == 1 then
		shaft(site, {
			Width = width,
			Depth = depth,
			Bottom = LOBBY,
			Top = height,
			Glass = glass,
			Trim = WHITE,
			BandHeight = 1.4,
			FinSpacing = 12,
			FinWidth = 0.7,
		})
		roof(site, Vector3.yAxis * height, width, depth, WHITE)
		buildCrownSigns(site, name, height - 8, width, depth)
	elseif style == 2 then
		shaft(site, {
			Width = width,
			Depth = depth,
			Bottom = LOBBY,
			Top = height,
			Glass = glass,
			Trim = CONCRETE,
			TrimMaterial = Enum.Material.Concrete,
			BandHeight = 4.5,
			FinSpacing = 14,
			FinWidth = 3.4,
		})
		roof(site, Vector3.yAxis * height, width, depth, CONCRETE)
		buildCrownSigns(site, name, height - 5, width, depth)
	elseif style == 3 then
		local bottom = LOBBY
		for tier, share in { 1, 0.8, 0.58 } do
			local top = LOBBY + (height - LOBBY) * ({ 0.5, 0.82, 1 })[tier]
			shaft(site, {
				Width = width * share,
				Depth = depth * share,
				Bottom = bottom,
				Top = top,
				Glass = glass,
				Trim = STONE,
				BandHeight = 2.4,
				FinSpacing = 11,
				FinWidth = 1.8,
			})
			bottom = top
		end
		buildSpire(site, Vector3.new(0, height, 0), 60, 5)
		sign(
			site,
			name,
			Vector3.new(0, LOBBY + 5, -depth / 2 - 0.3),
			Vector2.new(width * 0.6, 5),
			NAVY,
			CREAM
		)
	elseif style == 4 then
		shaft(site, {
			Width = width,
			Depth = depth,
			Bottom = LOBBY,
			Top = height,
			Glass = glass,
			Trim = BRONZE,
			TrimMaterial = Enum.Material.Metal,
			BandHeight = 3,
			FloorsPerBand = 4,
			FinSpacing = 6.5,
			FinWidth = 1.3,
		})
		local slope = Instance.new("WedgePart")
		slope.Name = "SlopedCrown"
		slope.Anchored = true
		slope.Size = Vector3.new(width - 2, 34, depth - 2)
		slope.CFrame = site.Frame * CFrame.new(0, height + 17, 0)
		slope.Color = glass
		slope.Material = Enum.Material.Glass
		slope.Reflectance = 0.12
		slope.Parent = site.Model
		sign(
			site,
			name,
			Vector3.new(0, height + 26, depth / 2 - 0.6),
			Vector2.new(width * 0.72, 8),
			NAVY,
			CREAM,
			true
		)
		sign(
			site,
			name,
			Vector3.new(0, LOBBY + 5, -depth / 2 - 0.3),
			Vector2.new(width * 0.6, 5),
			NAVY,
			CREAM
		)
	elseif style == 5 then
		buildRoundTower(site, name, height, glass)
	else
		-- Two slabs of different heights, with a recessed core joining them.
		local slab = width * 0.44
		for side, share in { [-1] = 1, [1] = 0.78 } do
			local top = LOBBY + (height - LOBBY) * share
			shaft(site, {
				X = side * (width - slab) / 2,
				Width = slab,
				Depth = depth,
				Bottom = LOBBY,
				Top = top,
				Glass = glass,
				Trim = WHITE,
				BandHeight = 1.6,
				FinSpacing = 9,
				FinWidth = 0.8,
			})
			roof(site, Vector3.new(side * (width - slab) / 2, top, 0), slab, depth, WHITE)
		end
		box(
			site,
			"Core",
			Vector3.new(0, LOBBY + (height - LOBBY) * 0.44, 0),
			Vector3.new(width * 0.14, (height - LOBBY) * 0.88, depth * 0.6),
			DARK_METAL,
			Enum.Material.Metal
		)
		sign(
			site,
			name,
			Vector3.new(-(width - slab) / 2, height - 8, -depth / 2 - 0.3),
			Vector2.new(slab * 0.9, 6),
			NAVY,
			CREAM
		)
	end
end

local function buildResidence(
	site: Site,
	name: string,
	height: number,
	random: Random,
	hasLobby: boolean?
)
	local width, depth = site.Width, site.Depth
	groundFloor(site, {
		Width = width,
		Depth = depth,
		Height = LOBBY,
		Trim = WHITE,
		Shops = pickShops(random),
		Awning = pick(AWNINGS, random),
		IsHollow = hasLobby,
	})
	local accent =
		pick({ Color3.fromRGB(226, 196, 160), Color3.fromRGB(170, 196, 200), WHITE, STONE }, random)
	-- Balconies run around a core that sits back from the lot's edge.
	const BALCONY = 6
	local coreWidth, coreDepth = width - BALCONY * 2, depth - BALCONY * 2
	local core = box(
		site,
		"Glass",
		Vector3.new(0, (LOBBY + height) / 2, 0),
		Vector3.new(coreWidth, height - LOBBY, coreDepth),
		pick(GLASSES, random),
		Enum.Material.Glass
	)
	core.Reflectance = 0.08
	local floors = math.floor((height - LOBBY) / FLOOR)
	for floor = 0, floors do
		local y = LOBBY + floor * FLOOR + 0.6
		-- Every few floors pulls in, which breaks up the stack of balconies.
		local inset = if floor % 6 == 5 or floor == floors then 5 else 0
		box(
			site,
			"Balcony",
			Vector3.new(0, y, 0),
			Vector3.new(width - inset, 1.2, depth - inset),
			WHITE
		)
		if floor < floors then
			local rail = box(
				site,
				"BalconyRail",
				Vector3.new(0, y + 2.2, 0),
				Vector3.new(width - inset - 0.6, 3.2, depth - inset - 0.6),
				Color3.fromRGB(190, 220, 226),
				Enum.Material.Glass
			)
			rail.Transparency = 0.6
			rail.CastShadow = false
		end
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			box(
				site,
				"CornerWall",
				Vector3.new(x * (coreWidth / 2), (LOBBY + height) / 2, z * (coreDepth / 2)),
				Vector3.new(9, height - LOBBY, 9),
				accent
			)
		end
	end
	local top = LOBBY + floors * FLOOR + 1.2
	roof(site, Vector3.yAxis * math.max(top, height), coreWidth, coreDepth, accent)
	local random2 = Random.new(site.Model.Name:len())
	for _, side in { -1, 1 } do
		local foot = site.Frame
			* Vector3.new(side * coreWidth * 0.3, math.max(top, height), -coreDepth * 0.32)
		WorldPlants.palm(foot, random2, site.Model)
	end
	sign(
		site,
		name,
		Vector3.new(0, 13.4, -depth / 2 - 7.6),
		Vector2.new(20, 2.6),
		DARK_METAL,
		CREAM
	)
end

local function buildHotel(site: Site, name: string, height: number, random: Random)
	local width, depth = site.Width, site.Depth
	local trim = pick({ STONE, Color3.fromRGB(232, 214, 196), WHITE }, random)
	groundFloor(site, {
		Width = width,
		Depth = depth,
		Height = LOBBY,
		Trim = trim,
		IsHollow = true,
	})
	shaft(site, {
		Width = width,
		Depth = depth - 12,
		Bottom = LOBBY,
		Top = height,
		Glass = GLASSES[4],
		Trim = trim,
		BandHeight = 3.4,
		FinSpacing = 13,
		FinWidth = 2.6,
	})
	for y = LOBBY + FLOOR, height - FLOOR, FLOOR do
		for _, side in { -1, 1 } do
			box(
				site,
				"Balcony",
				Vector3.new(0, y, side * (depth / 2 - 3.5)),
				Vector3.new(width * 0.62, 1, 6),
				WHITE
			)
			box(
				site,
				"BalconyRail",
				Vector3.new(0, y + 2, side * (depth / 2 - 0.8)),
				Vector3.new(width * 0.62, 3, 0.4),
				GOLD,
				Enum.Material.Metal
			)
		end
	end
	roof(site, Vector3.yAxis * height, width, depth - 12, trim)
	-- A sign standing on the roof, and a covered drop-off at the door.
	sign(
		site,
		name,
		Vector3.new(0, height + 10, -depth / 2 + 8),
		Vector2.new(width * 0.9, 11),
		Color3.fromRGB(120, 30, 40),
		CREAM
	)
	local reach = math.clamp(site.Gap - 6, 8, 24)
	box(
		site,
		"DropOffRoof",
		Vector3.new(0, 14, -depth / 2 - reach / 2),
		Vector3.new(36, 1.6, reach),
		trim
	)
	if site.Gap > 14 then
		for _, side in { -1, 1 } do
			cylinder(
				site,
				"DropOffColumn",
				Vector3.new(side * 16, 6.6, -depth / 2 - reach + 2),
				13.2,
				2.2,
				GOLD,
				Enum.Material.Metal
			)
		end
	end
end

local function buildBank(site: Site, name: string)
	const STEPS = 3
	const HALL = 34
	const TOP = 52
	const COLUMN_HEIGHT = 30
	local width, depth = site.Width, site.Depth
	-- The hall stands back behind its portico and steps.
	local portico = 14
	local hallDepth = depth - portico - STEPS * 2
	local hallZ = depth / 2 - hallDepth / 2
	local hallFront = hallZ - hallDepth / 2
	local stone = Enum.Material.Limestone
	WorldArchitecture.recordRoom(
		site,
		Vector3.new(0, STEPS, hallZ),
		Vector3.new(width - 4, HALL - STEPS, hallDepth - 4),
		0
	)
	for step = 1, STEPS do
		local tread = depth - (step - 1) * 2
		box(
			site,
			"Step",
			Vector3.new(0, step - 0.5, depth / 2 - tread / 2),
			Vector3.new(width, 1, tread),
			STONE,
			stone
		)
	end
	local wallHeight = HALL - STEPS
	local wallY = STEPS + wallHeight / 2
	box(
		site,
		"RoomWall",
		Vector3.new(0, wallY, depth / 2 - 1),
		Vector3.new(width, wallHeight, 2),
		STONE,
		stone
	)
	const DOORWAY = 12
	const DOOR_HEIGHT = 13
	local wing = (width - DOORWAY) / 2
	for _, side in { -1, 1 } do
		box(
			site,
			"RoomWall",
			Vector3.new(side * (width / 2 - 1), wallY, hallZ),
			Vector3.new(2, wallHeight, hallDepth),
			STONE,
			stone
		)
		box(
			site,
			"RoomWall",
			Vector3.new(side * (DOORWAY + wing) / 2, wallY, hallFront + 1),
			Vector3.new(wing, wallHeight, 2),
			STONE,
			stone
		)
		for _, x in { 0.26, 0.4 } do
			box(
				site,
				"TallWindow",
				Vector3.new(side * width * x, STEPS + 13, hallFront - 0.1),
				Vector3.new(7, 20, 0.6),
				Color3.fromRGB(88, 110, 120),
				Enum.Material.Glass
			)
		end
		for bay = 1, 3 do
			box(
				site,
				"TallWindow",
				Vector3.new(side * (width / 2 + 0.1), STEPS + 15, hallFront + hallDepth * bay / 4),
				Vector3.new(0.6, 20, 8),
				Color3.fromRGB(88, 110, 120),
				Enum.Material.Glass
			)
		end
	end
	box(
		site,
		"DoorHead",
		Vector3.new(0, STEPS + (DOOR_HEIGHT + wallHeight) / 2, hallFront + 1),
		Vector3.new(DOORWAY, wallHeight - DOOR_HEIGHT, 2),
		STONE,
		stone
	)
	box(
		site,
		"DoorArch",
		Vector3.new(0, STEPS + DOOR_HEIGHT + 0.5, hallFront - 0.3),
		Vector3.new(DOORWAY + 3, 1.4, 1.2),
		GOLD,
		Enum.Material.Metal
	)
	-- The upper storey reaches forward over the columns.
	local upperDepth = hallDepth + portico
	box(
		site,
		"UpperStorey",
		Vector3.new(0, (HALL + TOP) / 2, depth / 2 - upperDepth / 2),
		Vector3.new(width, TOP - HALL, upperDepth),
		STONE,
		stone
	)
	local columns = 6
	for index = 1, columns do
		local x = -width / 2 + 5 + (width - 10) * (index - 1) / (columns - 1)
		local z = hallFront - portico + 4
		cylinder(
			site,
			"BankColumn",
			Vector3.new(x, STEPS + COLUMN_HEIGHT / 2, z),
			COLUMN_HEIGHT,
			4.6,
			STONE:Lerp(WHITE, 0.4),
			stone
		)
		for _, y in { STEPS + 0.8, HALL - 0.8 } do
			box(site, "ColumnBlock", Vector3.new(x, y, z), Vector3.new(6, 1.6, 6), STONE, stone)
		end
	end
	box(
		site,
		"Cornice",
		Vector3.new(0, TOP + 1, depth / 2 - upperDepth / 2),
		Vector3.new(width + 3, 2, upperDepth + 3),
		STONE:Lerp(WHITE, 0.3),
		stone
	)
	for _, side in { -1, 1 } do
		local gable = Instance.new("WedgePart")
		gable.Name = "Pediment"
		gable.Anchored = true
		gable.Size = Vector3.new(8, 13, width / 2)
		gable.CFrame = site.Frame
			* CFrame.new(side * width / 4, TOP + 8.5, depth / 2 - upperDepth + 4)
			* CFrame.Angles(0, -side * math.pi / 2, 0)
		gable.Color = STONE
		gable.Material = stone
		gable.Parent = site.Model
	end
	sign(
		site,
		name,
		Vector3.new(0, HALL + 9, depth / 2 - upperDepth - 0.2),
		Vector2.new(width * 0.76, 7),
		STONE:Lerp(DARK_METAL, 0.6),
		GOLD
	)
	box(
		site,
		"RoomLight",
		Vector3.new(0, HALL - 0.3, hallZ),
		Vector3.new(width * 0.5, 0.4, hallDepth * 0.5),
		Color3.fromRGB(255, 244, 222),
		Enum.Material.Neon
	)
end

local function buildGarage(site: Site, name: string)
	const LEVEL = 12
	const LEVELS = 6
	local width, depth = site.Width, site.Depth
	for level = 1, LEVELS do
		local y = level * LEVEL
		box(
			site,
			"Deck",
			Vector3.new(0, y - 0.75, 0),
			Vector3.new(width, 1.5, depth),
			CONCRETE,
			Enum.Material.Concrete
		)
		for _, side in { -1, 1 } do
			box(
				site,
				"DeckWall",
				Vector3.new(0, y + 1.6, side * (depth / 2 - 0.5)),
				Vector3.new(width, 3.6, 1),
				WHITE,
				Enum.Material.Concrete
			)
			box(
				site,
				"DeckWall",
				Vector3.new(side * (width / 2 - 0.5), y + 1.6, 0),
				Vector3.new(1, 3.6, depth),
				WHITE,
				Enum.Material.Concrete
			)
		end
	end
	for x = -1, 1 do
		for z = -1, 1 do
			-- The middle of the front stays clear for cars.
			if x == 0 and z == -1 then
				continue
			end
			box(
				site,
				"Column",
				Vector3.new(x * (width / 2 - 2), LEVEL * LEVELS / 2, z * (depth / 2 - 2)),
				Vector3.new(3, LEVEL * LEVELS, 3),
				CONCRETE,
				Enum.Material.Concrete
			)
		end
	end
	box(
		site,
		"StairTower",
		Vector3.new(width / 2 - 8, LEVEL * LEVELS / 2 + 7, depth / 2 - 8),
		Vector3.new(15, LEVEL * LEVELS + 14, 15),
		Color3.fromRGB(56, 104, 150)
	)
	sign(
		site,
		name,
		Vector3.new(0, LEVEL + 1.6, -depth / 2 - 0.3),
		Vector2.new(40, 3.4),
		Color3.fromRGB(28, 84, 160),
		CREAM
	)
	sign(
		site,
		"P",
		Vector3.new(-width / 2 + 8, LEVEL * 3.4, -depth / 2 - 0.4),
		Vector2.new(12, 14),
		Color3.fromRGB(28, 84, 160),
		CREAM
	)
end

local function buildRestaurant(site: Site, name: string, random: Random)
	const TOP = 34
	local width, depth = site.Width, site.Depth
	local accent = pick(AWNINGS, random)
	groundFloor(site, {
		Width = width,
		Depth = depth,
		Height = LOBBY,
		Trim = Color3.fromRGB(168, 92, 70),
		TrimMaterial = Enum.Material.Brick,
		Shops = { "Dining", "Bar", "Terrace", "Wine" },
		Awning = accent,
		IsHollow = true,
	})
	-- The second floor covers the back half; the front half is an open terrace.
	shaft(site, {
		Z = depth / 4,
		Width = width,
		Depth = depth / 2,
		Bottom = LOBBY,
		Top = TOP,
		Glass = GLASSES[4],
		Trim = Color3.fromRGB(168, 92, 70),
		TrimMaterial = Enum.Material.Brick,
		BandHeight = 4,
		FinSpacing = 14,
		FinWidth = 3,
	})
	roof(site, Vector3.new(0, TOP, depth / 4), width, depth / 2, WHITE)
	box(
		site,
		"TerraceWall",
		Vector3.new(0, LOBBY + 1.7, -depth / 2 + 0.6),
		Vector3.new(width, 3.4, 1.2),
		Color3.fromRGB(168, 92, 70),
		Enum.Material.Brick
	)
	for _, x in { -0.32, 0, 0.32 } do
		WorldArchitecture.patioTable(site, Vector3.new(width * x, LOBBY, -depth * 0.28), accent)
		if site.Gap > 20 and x ~= 0 then
			WorldArchitecture.patioTable(site, Vector3.new(width * x, 0, -depth / 2 - 11), accent)
		end
	end
	sign(site, name, Vector3.new(0, TOP + 5, -0.4), Vector2.new(width * 0.7, 7), DARK_METAL, CREAM)
end

local function buildTransit(site: Site, name: string)
	local width, depth = site.Width, site.Depth
	-- A hall at the back and covered bus bays in front of it.
	local hall: Site = table.clone(site)
	hall.Depth = depth * 0.36
	hall.Frame = site.Frame * CFrame.new(0, 0, depth * 0.32)
	groundFloor(hall, {
		Width = width,
		Depth = hall.Depth,
		Height = 24,
		Trim = WHITE,
		IsHollow = true,
	})
	roof(hall, Vector3.yAxis * 24, width, hall.Depth, WHITE)
	sign(
		hall,
		name,
		Vector3.new(0, 22, -hall.Depth / 2 - 0.3),
		Vector2.new(width * 0.8, 3.6),
		Color3.fromRGB(24, 110, 120),
		CREAM
	)
	for bay, z in { -0.36, -0.12 } do
		local platform = depth * z
		box(
			site,
			"Platform",
			Vector3.new(0, 0.4, platform),
			Vector3.new(width * 0.84, 0.8, 9),
			CONCRETE,
			Enum.Material.Concrete
		)
		local canopy = box(
			site,
			"BusCanopy",
			Vector3.new(0, 15, platform),
			Vector3.new(width * 0.9, 1, 14),
			Color3.fromRGB(24, 110, 120)
		)
		canopy.CFrame *= CFrame.Angles(math.rad(4), 0, 0)
		for _, x in { -0.34, 0, 0.34 } do
			box(
				site,
				"CanopyPost",
				Vector3.new(width * x, 7.6, platform),
				Vector3.new(1.2, 14.4, 1.2),
				DARK_METAL
			)
		end
		WorldArchitecture.bench(site, Vector3.new(width * 0.17, 0.8, platform))
		WorldArchitecture.bench(site, Vector3.new(-width * 0.17, 0.8, platform))
		sign(
			site,
			`Bay {bay}`,
			Vector3.new(-width * 0.4, 12, platform - 5),
			Vector2.new(7, 2.6),
			NAVY,
			CREAM
		)
	end
	box(
		site,
		"ClockTower",
		Vector3.new(width / 2 - 6, 30, depth / 2 - 6),
		Vector3.new(10, 60, 10),
		WHITE
	)
	sign(
		site,
		"12:00",
		Vector3.new(width / 2 - 6, 53, depth / 2 - 11.2),
		Vector2.new(9, 5),
		DARK_METAL,
		GOLD
	)
end

local function buildPlaza(site: Site, name: string, random: Random)
	local width, depth = site.Width, site.Depth
	cylinder(site, "FountainRim", Vector3.new(0, 1, 0), 2, 34, STONE, Enum.Material.Limestone)
	local pool = cylinder(site, "FountainWater", Vector3.new(0, 1.7, 0), 1.2, 31, WATER)
	pool.Material = Enum.Material.Glass
	cylinder(site, "FountainStem", Vector3.new(0, 5, 0), 8, 3, STONE, Enum.Material.Limestone)
	cylinder(site, "FountainBowl", Vector3.new(0, 7.4, 0), 1.4, 14, STONE, Enum.Material.Limestone)
	-- Three leaning blades, the plaza's sculpture.
	for index = 1, 3 do
		local blade = box(
			site,
			"Sculpture",
			Vector3.new(0, 19, 0),
			Vector3.new(4, 26, 0.8),
			GOLD,
			Enum.Material.Metal
		)
		blade.CFrame *= CFrame.Angles(0, index * 2 * math.pi / 3, 0) * CFrame.new(0, 0, 3) * CFrame.Angles(
			math.rad(10),
			0,
			0
		)
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local corner = Vector3.new(x * (width / 2 - 10), 0, z * (depth / 2 - 8))
			WorldArchitecture.planter(site, corner, 16, random)
			WorldArchitecture.bench(site, corner - Vector3.new(0, 0, z * 7))
			local foot = site.Frame * (corner - Vector3.new(x * 12, 0, 0))
			WorldPlants.plant("ShadeTree", foot, random:NextNumber(0.9, 1.1), random, site.Model)
		end
	end
	sign(
		site,
		name,
		Vector3.new(0, 2.4, -depth / 2 + 3),
		Vector2.new(20, 3.6),
		STONE:Lerp(DARK_METAL, 0.6),
		CREAM
	)
end

local function buildSkylineTower(site: Site, height: number)
	const LOBBY_HEIGHT = 26
	local glass = Color3.fromRGB(70, 124, 176)
	groundFloor(site, {
		Width = site.Width,
		Depth = site.Depth,
		Height = LOBBY_HEIGHT,
		Trim = WHITE,
		IsHollow = true,
	})
	local tiers = { { 0.94, 0.36 }, { 0.78, 0.66 }, { 0.62, 0.88 }, { 0.44, 1 } }
	local bottom = LOBBY_HEIGHT
	for index, tier in tiers do
		local width, top = site.Width * tier[1], height * tier[2]
		shaft(site, {
			Width = width,
			Depth = width,
			Bottom = bottom,
			Top = top,
			Glass = glass:Lerp(WHITE, (index - 1) * 0.06),
			Trim = WHITE,
			BandHeight = 1.6,
			FinSpacing = 15,
			FinWidth = 1.4,
		})
		-- Lit ledge where each tier steps in.
		local ledge = box(
			site,
			"LightLedge",
			Vector3.new(0, top + 0.6, 0),
			Vector3.new(width + 1.5, 1.2, width + 1.5),
			Color3.fromRGB(180, 226, 255),
			Enum.Material.Neon
		)
		ledge.CastShadow = false
		for _, x in { -1, 1 } do
			for _, z in { -1, 1 } do
				box(
					site,
					"CornerFin",
					Vector3.new(x * width / 2, (bottom + top) / 2 + 5, z * width / 2),
					Vector3.new(5, top - bottom + 10, 5),
					WHITE
				)
			end
		end
		bottom = top
	end
	buildSpire(site, Vector3.new(0, height, 0), 120, 9)
	sign(
		site,
		"Skyline Tower",
		Vector3.new(0, LOBBY_HEIGHT - 2, -site.Depth / 2 - 0.3),
		Vector2.new(60, 3.6),
		NAVY,
		CREAM
	)
end

local function buildPoliceHeadquarters(site: Site)
	const TOP = 72
	const WING_TOP = 46
	local width, depth = site.Width, site.Depth
	local mainWidth = width * 0.62
	local wingWidth = width - mainWidth
	local navy = Color3.fromRGB(34, 54, 108)

	local main: Site = table.clone(site)
	main.Width = mainWidth
	main.Frame = site.Frame * CFrame.new(-(width - mainWidth) / 2, 0, 0)
	groundFloor(main, {
		Width = mainWidth,
		Depth = depth,
		Height = 20,
		Trim = CONCRETE,
		TrimMaterial = Enum.Material.Concrete,
		IsHollow = true,
	})
	shaft(main, {
		Width = mainWidth,
		Depth = depth,
		Bottom = 20,
		Top = TOP,
		Glass = GLASSES[4],
		Trim = CONCRETE,
		TrimMaterial = Enum.Material.Concrete,
		BandHeight = 5,
		FinSpacing = 16,
		FinWidth = 3.5,
	})
	box(main, "BlueBand", Vector3.new(0, 22, 0), Vector3.new(mainWidth + 1, 3.5, depth + 1), navy)
	sign(
		main,
		"Solmare Bay Police",
		Vector3.new(0, TOP - 7, -depth / 2 - 0.4),
		Vector2.new(mainWidth * 0.8, 9),
		navy,
		CREAM
	)

	local wing: Site = table.clone(site)
	wing.Width = wingWidth
	wing.Frame = site.Frame * CFrame.new((width - wingWidth) / 2, 0, 0)
	shaft(wing, {
		Width = wingWidth,
		Depth = depth,
		Bottom = 0,
		Top = WING_TOP,
		Glass = GLASSES[4],
		Trim = CONCRETE,
		TrimMaterial = Enum.Material.Concrete,
		BandHeight = 5,
		FinSpacing = 19,
		FinWidth = 3.5,
	})
	box(
		wing,
		"GarageWall",
		Vector3.new(0, 8, -depth / 2 + 1),
		Vector3.new(wingWidth + 0.4, 16, 3),
		CONCRETE,
		Enum.Material.Concrete
	)
	for _, side in { -1, 1 } do
		box(
			wing,
			"GarageDoor",
			Vector3.new(side * wingWidth / 4, 6.5, -depth / 2 - 0.6),
			Vector3.new(wingWidth / 2 - 8, 13, 0.6),
			Color3.fromRGB(206, 208, 208),
			Enum.Material.DiamondPlate
		)
	end
	sign(
		wing,
		"Vehicle Bay",
		Vector3.new(0, 14.6, -depth / 2 - 0.8),
		Vector2.new(24, 2.4),
		navy,
		CREAM
	)

	-- The helipad takes the front of the main roof, clear of the mast.
	box(main, "RoofDeck", Vector3.new(0, TOP + 0.5, 0), Vector3.new(mainWidth, 1, depth), CONCRETE)
	cylinder(main, "Helipad", Vector3.new(0, TOP + 2, -depth * 0.16), 2, 62, DARK_METAL)
	cylinder(main, "HelipadRing", Vector3.new(0, TOP + 2.05, -depth * 0.16), 2, 54, GOLD)
	cylinder(main, "HelipadCenter", Vector3.new(0, TOP + 2.1, -depth * 0.16), 2, 50, DARK_METAL)
	for _, bar in { { -7, 4, 24 }, { 7, 4, 24 }, { 0, 14, 4 } } do
		box(
			main,
			"HelipadMark",
			Vector3.new(bar[1], TOP + 3.15, -depth * 0.16),
			Vector3.new(bar[2], 0.1, bar[3]),
			WHITE
		)
	end
	box(
		main,
		"RoofPlant",
		Vector3.new(0, TOP + 6, depth * 0.36),
		Vector3.new(mainWidth * 0.5, 11, 24),
		CONCRETE
	)
	buildSpire(main, Vector3.new(mainWidth * 0.3, TOP + 1, depth * 0.36), 44, 2)
	for index = -1, 1 do
		local x = index * 9
		local z = -depth / 2 - math.clamp(site.Gap * 0.5, 5, 14)
		local pole = Vector3.new(x + mainWidth * 0.34, 0, z)
		cylinder(main, "FlagPole", pole + Vector3.yAxis * 16, 32, 0.6, WHITE)
		local flag = box(
			main,
			"Flag",
			pole + Vector3.new(3.8, 28.5, 0),
			Vector3.new(7, 4.4, 0.2),
			({ navy, WHITE, Color3.fromRGB(24, 110, 120) })[index + 2],
			Enum.Material.Fabric
		)
		flag.CanCollide = false
	end
end

local function dressHospital(site: Site)
	const RED = Color3.fromRGB(196, 36, 44)
	local front = -site.Depth / 2
	local over = Vector3.new(0, LOBBY + 3, front - 0.9)
	sign(site, "Emergency", over, Vector2.new(30, 4.4), RED, CREAM)
	for _, side in { -1, 1 } do
		local middle = Vector3.new(side * 21, LOBBY + 3, front - 0.8)
		for _, size in { Vector3.new(6, 2, 0.5), Vector3.new(2, 6, 0.55) } do
			box(site, "HospitalCross", middle, size, RED, Enum.Material.Neon).CanCollide = false
		end
	end
end

local function buildLots(field: WorldTerrain.Field, network: WorldRoads.Network, folder: Instance)
	const OFFICE_STYLES = 6
	local random = Random.new(SEED)
	local used: { [string]: number } = {}
	local center = WorldLayout.SpawnPosition
	for _, landmark in WorldLayout.Landmarks do
		if landmark.Name == "SkylineTower" then
			center = landmark.Position
		end
	end
	for index, lot in WorldSites.takeLots(folder, center, 1300) do
		local outer = OUTER_PROGRAM[(index - 1) % #OUTER_PROGRAM + 1]
		local use = PROGRAM[index] or outer
		local count = (used[use] or 0) + 1
		used[use] = count
		local names = NAMES[use]
		local name = names[(count - 1) % #names + 1]
		if count > #names then
			name ..= ` {(count - 1) // #names + 1}`
		end

		if index == HOSPITAL_LOT then
			use, name = "Hospital", "Solmare Bay Medical Center"
		end

		local site = WorldSites.createLotSite(field, network, lot, name)
		WorldArchitecture.grounds(site, random)

		-- Taller toward the center, in whole floors, with some lots breaking ranks.
		local rise = 0.45 + lot.Closeness * 0.9 + random:NextNumber(-0.25, 0.3)
		local floors = math.max(math.round(rise * 22), 8)
		local height = LOBBY + floors * FLOOR
		if use == "Office" then
			buildOffice(site, name, height, (count - 1) % OFFICE_STYLES + 1, random, false)
		elseif use == "Hospital" then
			-- Drawn and dropped, so the lots after this one stay as they were.
			pickShops(random)
			buildOffice(site, name, height, (count - 1) % OFFICE_STYLES + 1, random, true)
			dressHospital(site)
		elseif use == "BankTower" then
			buildOffice(site, name, height, 4, random, true)
		elseif use == "Bank" then
			buildBank(site, name)
		elseif use == "Hotel" then
			buildHotel(site, name, LOBBY + math.round(floors * 0.8) * FLOOR, random)
		elseif use == "Residence" then
			buildResidence(site, name, LOBBY + math.round(floors * 0.9) * FLOOR, random)
		elseif use == "Garage" then
			buildGarage(site, name)
		elseif use == "Restaurant" then
			buildRestaurant(site, name, random)
		elseif use == "Transit" then
			buildTransit(site, name)
		else
			buildPlaza(site, name, random)
		end
		WorldSites.finish(
			site,
			string.format("FIN-%02d", index),
			use,
			RESERVED[use] == true,
			folder
		)
		task.wait()
	end
end

local function buildLandmark(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	landmarks: Instance,
	name: string,
	id: string,
	use: string,
	build: (site: Site, height: number) -> ()
)
	local site, height = WorldSites.takeLandmark(field, network, landmarks, name)
	WorldArchitecture.grounds(site, Random.new(SEED))
	build(site, height)
	WorldSites.finish(site, id, use, true, landmarks)
end

local Module = {}

Module.LobbyHeight = LOBBY
Module.buildResidence = buildResidence
Module.buildHotel = buildHotel
Module.buildGarage = buildGarage

--[[
	Replaces the Financial District's plain blocks, and its two landmark blocks,
	with finished exteriors. Run after the city massing and landmarks are built.
]]
function Module.buildAsync(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	districts: Instance,
	landmarks: Instance
)
	local folder = districts:FindFirstChild(DISTRICT)
	if not folder then
		error("The city massing has no Financial District")
	end
	buildLots(field, network, folder)
	buildLandmark(field, network, landmarks, "SkylineTower", "FIN-L1", "Office", buildSkylineTower)
	buildLandmark(
		field,
		network,
		landmarks,
		"PoliceHeadquarters",
		"FIN-L2",
		"Police",
		buildPoliceHeadquarters
	)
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

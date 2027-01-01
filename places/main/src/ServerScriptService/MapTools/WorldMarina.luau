--!strict

--[[
	Turns the Marina District's plain blocks into apartment towers, mansions,
	restaurants, a yacht club, and a boat showroom, around the harbor.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldCommercial = require("./WorldCommercial")
const WorldDowntown = require("./WorldDowntown")
const WorldHarbor = require("./WorldHarbor")
const WorldHouses = require("./WorldHouses")
const WorldInfill = require("./WorldInfill")
const WorldKit = require("./WorldKit")
const WorldLayout = require("./WorldLayout")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")
const WorldSites = require("./WorldSites")
const WorldStreetscape = require("./WorldStreetscape")
const WorldSuburbs = require("./WorldSuburbs")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site
type Use =
	"Restaurant"
	| "YachtClub"
	| "BoatShowroom"
	| "Hotel"
	| "Tower"
	| "Mansion"
	| "Condos"
	| "Boutique"
	| "Gallery"
	| "Cafe"
type Hall = {
	Name: string,
	Height: number,
	Wall: Color3,
	Accent: Color3,
	Floor: Enum.Material,
	-- Depth of the deck on the water side.
	Terrace: number,
}

const DISTRICT = "MarinaDistrict"
const SEED = 1010
const CENTER = Vector2.new(-420, 1100)
const FARTHEST_STREET = 200

const WHITE = Color3.fromRGB(244, 242, 236)
const CREAM = Color3.fromRGB(250, 244, 228)
const PINK = Color3.fromRGB(206, 158, 140)
const ROSE = Color3.fromRGB(178, 116, 102)
const STONE = Color3.fromRGB(214, 206, 192)
const NAVY = Color3.fromRGB(26, 54, 88)
const TEAL = Color3.fromRGB(30, 122, 128)
const CORAL = Color3.fromRGB(222, 104, 82)
const ORANGE = Color3.fromRGB(222, 112, 58)
const DARK = Color3.fromRGB(46, 50, 56)
const GLASS = Color3.fromRGB(126, 176, 192)
const TEAK = Color3.fromRGB(166, 126, 88)
const GOLD = Color3.fromRGB(212, 172, 96)

-- One use for each lot, from the one nearest the ferry dock outward.
const USES: { Use } = {
	"Restaurant",
	"YachtClub",
	"BoatShowroom",
	"Hotel",
	"Tower",
	"Mansion",
	"Mansion",
	"Mansion",
	"Tower",
	"Tower",
	"Tower",
	"Tower",
	"Tower",
	"Boutique",
	"Cafe",
	"Mansion",
	"Tower",
	"Tower",
	"Condos",
	"Tower",
	"Tower",
	"Gallery",
	"Mansion",
	"Tower",
	"Mansion",
	"Condos",
	"Boutique",
	"Mansion",
	"Condos",
	"Condos",
}
-- Mansions on the beach, which get docks of their own.
const DOCK_LOTS = { [7] = true, [8] = true } :: { [number]: boolean? }

const NAMES: { [string]: { string } } = {
	BoatShowroom = { "Bluewater Boats" },
	Boutique = { "Salt & Linen", "Marlowe Jewelers" },
	Cafe = { "Halyard Coffee" },
	Condos = { "The Mainsail", "Lagoon Terrace", "Spinnaker House", "The Leeward" },
	Gallery = { "Tidal Gallery" },
	Hotel = { "The Breakwater Hotel" },
	Mansion = {
		"Villa Marisol",
		"Casa Brisa",
		"The Glasshouse",
		"Villa Coralina",
		"Palmera House",
		"Seaglass Estate",
		"Villa Azul",
	},
	Restaurant = { "Saltline Grill" },
	Tower = {
		"One Marina",
		"The Regatta",
		"Solmare Towers",
		"Pearl Residences",
		"The Meridian",
		"Aqualina",
		"Harbor Crest",
		"The Windlass",
		"Opal Bay",
		"The Catalina",
		"Bayline Residences",
	},
	YachtClub = { "Solmare Yacht Club" },
} :: { [string]: { string } }
const RESERVED_FOR: { [string]: string? } = {
	BoatShowroom = "BoatDealership",
	Cafe = "Restaurant",
	Condos = "PlayerHousing",
	Hotel = "Hotel",
	Mansion = "PlayerHousing",
	Restaurant = "Restaurant",
	Tower = "PlayerHousing",
	YachtClub = "SocialClub",
}

local box = WorldArchitecture.box
local cylinder = WorldArchitecture.cylinder
local sign = WorldArchitecture.sign

local function put(
	site: Site,
	name: string,
	x: number,
	z: number,
	degrees: number,
	y: number?
): Model
	local spot = CFrame.new(x, y or 0.12, z) * CFrame.Angles(0, math.rad(degrees), 0)
	return WorldProps.place(name, site.Frame * spot, site.Model)
end

local function plant(site: Site, name: string, position: Vector3, scale: number, random: Random)
	WorldPlants.plant(name, site.Frame * position, scale, random, site.Model)
end

-- A site in world positions, for things that lie between the lots.
local function createGround(name: string): Site
	local model = Instance.new("Model")
	model.Name = name
	return {
		Frame = CFrame.identity,
		Width = 0,
		Depth = 0,
		Base = 2,
		Gap = 0,
		Walk = 0,
		WalkDrop = 0,
		Model = model,
	}
end

local function layPath(site: Site, from: Vector3, to: Vector3, width: number, color: Color3)
	const THICKNESS = 1.6
	local path = box(
		site,
		"Path",
		Vector3.zero,
		Vector3.new(width, THICKNESS, (to - from).Magnitude),
		color,
		Enum.Material.Brick
	)
	path.CFrame = CFrame.lookAt(from:Lerp(to, 0.5), to) * CFrame.new(0, -THICKNESS / 2, 0)
end

-- Takes away the plants and benches standing in a path's way.
local function clearWay(frame: CFrame, size: Vector3)
	const OWNERS = { Streetscape = true, Promenade = true } :: { [string]: boolean? }
	for _, part in workspace:GetPartBoundsInBox(frame + Vector3.yAxis * 6, size) do
		local model = part.Parent
		while model and model.Parent and not OWNERS[model.Parent.Name] do
			model = model.Parent
		end
		if model and model:IsA("Model") then
			model:Destroy()
		end
	end
end

-- From a door on the water side to the nearest part of the promenade.
local function joinPromenade(site: Site, from: Vector3)
	const INSIDE = 24
	local start = site.Frame * from
	local z = math.clamp(start.Z, 805, 1405)
	local y = WorldHarbor.PromenadeY - 0.06
	local finish = Vector3.new(WorldHarbor.getEdge(z) - INSIDE, y, z)
	if start.X < finish.X then
		local ground = createGround("Path")
		ground.Model = site.Model
		layPath(ground, Vector3.new(start.X, start.Y - 0.05, start.Z), finish, 10, PINK)
		clearWay(CFrame.new(finish), Vector3.new(16, 10, 10))
	end
end

local function furnishDining(site: Site, x: number, z: number)
	for index = -2, 2 do
		put(site, "ShopCounter", -x + 3, index * 5, -90)
		put(site, "Kitchen_BarStool", -x + 6.4, index * 5, 90)
	end
	put(site, "Espresso", -x + 3, 5, -90, 3.1)
	put(site, "CoffeeMachine", -x + 3, 0, -90, 3.1)
	for tableX = -x + 14, x - 6, 10 do
		for tableZ = -z + 7, z - 7, 9 do
			-- Leaves the way between the two doors open.
			if math.abs(tableX) > 9 then
				WorldArchitecture.diningTable(site, Vector3.new(tableX, 0, tableZ))
			end
		end
	end
	put(site, "ArtCoast", x - 0.4, 0, 90, 6)
end

local function furnishLounge(site: Site, x: number, z: number)
	for _, side in { -1, 1 } do
		local middle = side * (x * 0.5 + 5)
		put(site, "Rug 2", middle, 0, 0)
		put(site, "Furniture_CoffeeTable", middle, 0, 0)
		put(site, "Couch_Double", middle, 6, 0)
		put(site, "ArmChair", middle - 6, -1, -90)
		put(site, "ArmChair", middle + 6, -1, 90)
		put(site, "PlanterSquare", side * (x - 6), z - 5, 0)
	end
	for index = -1, 1 do
		put(site, "ShopCounter", x - 3, -z + 12 + index * 5, 90)
	end
	put(site, "ArtBoats", -x + 0.4, 0, -90, 6)
end

local function furnishShop(site: Site, x: number, z: number)
	for _, side in { -1, 1 } do
		for row = 0, 2 do
			put(site, "Display_Case_Wide", side * (x * 0.5 + 4), -z + 9 + row * 7, 0)
			put(site, "ShopShelfB", side * (x - 1.4), -z + 8 + row * 6, side * 90)
		end
	end
	put(site, "ShopCounter", 0, z - 6, 0)
	put(site, "ArtCoast", 0, z - 0.4, 0, 6)
end

local function furnishGallery(site: Site, x: number, z: number)
	for index = -2, 2 do
		local name = if index % 2 == 0 then "ArtBoats" else "ArtCoast"
		put(site, name, index * x * 0.36, z - 0.4, 0, 5.5)
	end
	for _, side in { -1, 1 } do
		put(site, "ArtCoast", side * (x - 0.4), 0, side * 90, 5.5)
		put(site, "WoodBench", side * x * 0.5, 0, 0)
		cylinder(site, "Plinth", Vector3.new(side * x * 0.5, 1.6, -z * 0.5), 3.2, 3, WHITE)
	end
end

const ROOMS: { [string]: (site: Site, x: number, z: number) -> () } = {
	Boutique = furnishShop,
	Cafe = furnishDining,
	Condos = furnishLounge,
	Gallery = furnishGallery,
	Restaurant = furnishDining,
	YachtClub = furnishLounge,
}

local function lightRoom(site: Site, height: number)
	for _, x in { -0.25, 0.25 } do
		for _, z in { -0.25, 0.25 } do
			put(site, "CeilingLight", x * site.Width, z * site.Depth, 0, height)
		end
	end
end

--[[
	A glass-fronted hall with open doors on both the street side and the water
	side, and a deck toward the water, which is the site's +Z.
]]
local function buildHall(site: Site, hall: Hall)
	const DOORWAY, DOOR_HEIGHT, THICKNESS = 11, 10, 1.2
	local width, depth, height = site.Width, site.Depth, hall.Height
	box(
		site,
		"RoomFloor",
		Vector3.new(0, 0.05, 0),
		Vector3.new(width - 2, 0.16, depth - 2),
		if hall.Floor == Enum.Material.WoodPlanks then TEAK else STONE,
		hall.Floor
	)
	for _, side in { -1, 1 } do
		local x = side * (width - THICKNESS) / 2
		box(
			site,
			"RoomWall",
			Vector3.new(x, height / 2, 0),
			Vector3.new(THICKNESS, height, depth),
			hall.Wall
		)
		for index = -1, 1 do
			box(
				site,
				"Window",
				Vector3.new(x, height * 0.52, index * depth * 0.28),
				Vector3.new(THICKNESS + 0.5, height * 0.56, depth * 0.16),
				GLASS,
				Enum.Material.Glass
			).Reflectance =
				0.12
		end

		local z = side * (depth - THICKNESS) / 2
		local paneWidth = (width - DOORWAY) / 2 - THICKNESS
		for _, half in { -1, 1 } do
			local middle = half * (DOORWAY + paneWidth) / 2
			local pane = box(
				site,
				"Glass",
				Vector3.new(middle, height / 2, z),
				Vector3.new(paneWidth, height, 0.4),
				GLASS,
				Enum.Material.Glass
			)
			pane.Transparency = 0.5
			pane.CastShadow = false
			local bays = math.max(paneWidth // 9, 1)
			for bay = 0, bays do
				local mullion = middle + half * (bay / bays - 0.5) * paneWidth
				box(
					site,
					"Column",
					Vector3.new(mullion, height / 2, z),
					Vector3.new(0.9, height, THICKNESS),
					WHITE
				)
			end
		end
		box(
			site,
			"Transom",
			Vector3.new(0, (DOOR_HEIGHT + height) / 2, z),
			Vector3.new(DOORWAY, height - DOOR_HEIGHT, 0.6),
			hall.Accent
		)
	end

	-- The roof reaches farthest over the deck.
	const EAVE, WATER_EAVE = 4, 11
	local roofDepth = depth + EAVE + WATER_EAVE
	local roofZ = (WATER_EAVE - EAVE) / 2
	box(
		site,
		"RoofSlab",
		Vector3.new(0, height + 0.8, roofZ),
		Vector3.new(width + EAVE * 2, 1.6, roofDepth),
		WHITE
	)
	box(
		site,
		"RoofBand",
		Vector3.new(0, height + 2.2, roofZ),
		Vector3.new(width + EAVE * 2 - 1.6, 1.2, roofDepth - 1.6),
		hall.Accent
	)
	for _, side in { -1, 1 } do
		cylinder(
			site,
			"EavePost",
			Vector3.new(side * (width / 2 + 1), height / 2, depth / 2 + WATER_EAVE - 2),
			height,
			1,
			WHITE
		)
		local board =
			Vector3.new(0, height + 5.6, side * (depth / 2 + (if side == 1 then 8 else 2)))
		local size = Vector2.new(math.min(width * 0.7, 40), 5)
		sign(site, hall.Name, board, size, hall.Accent, CREAM, side == 1)
	end
	put(site, "RoofAC", width * 0.25, 0, 0, height + 2.8)
	put(site, "Skylight", -width * 0.2, 0, 0, height + 2.8)

	local deckZ = depth / 2 + hall.Terrace / 2 + 1
	box(
		site,
		"TerraceDeck",
		Vector3.new(0, -1, deckZ),
		Vector3.new(width + 6, 2, hall.Terrace),
		TEAK,
		Enum.Material.WoodPlanks
	)
	for _, side in { -1, 1 } do
		for x = 14, width / 2, 14 do
			for z = 8, hall.Terrace - 6, 12 do
				put(site, "UmbrellaTable", side * x, depth / 2 + z + 2, 0, 0)
			end
		end
		for x = 10, width / 2, 11 do
			put(site, "PlanterLong", side * (x + 1), depth / 2 + hall.Terrace - 1, 180, 0)
		end
	end
	joinPromenade(site, Vector3.new(0, 0, depth / 2 + hall.Terrace))
end

-- The part of a lot that a hall takes up, at the front of it.
local function takeFront(lot: Site, depth: number): Site
	local site = table.clone(lot)
	site.Depth = depth
	site.Frame *= CFrame.new(0, 0, (depth - lot.Depth) / 2)
	return site
end

local function buildRestaurant(lot: Site, name: string, random: Random)
	local site = takeFront(lot, math.min(lot.Depth, 48))
	WorldArchitecture.grounds(site, random)
	buildHall(site, {
		Name = name,
		Height = 15,
		Wall = WHITE,
		Accent = CORAL,
		Floor = Enum.Material.WoodPlanks,
		Terrace = 30,
	})
	furnishDining(site, site.Width / 2 - 1.2, site.Depth / 2 - 1.2)
	lightRoom(site, 8.8)
end

local function buildYachtClub(lot: Site, name: string, random: Random)
	const HEIGHT, TOP = 16, 32
	local site = takeFront(lot, math.min(lot.Depth, 52))
	WorldArchitecture.grounds(site, random)
	buildHall(site, {
		Name = name,
		Height = HEIGHT,
		Wall = CREAM,
		Accent = NAVY,
		Floor = Enum.Material.WoodPlanks,
		Terrace = 26,
	})
	furnishLounge(site, site.Width / 2 - 1.2, site.Depth / 2 - 1.2)
	lightRoom(site, 9.8)
	-- A lookout over the harbor, and signal flags.
	local tower = Vector3.new(-site.Width / 2 + 9, 0, -site.Depth / 2 + 10)
	box(
		site,
		"Tower",
		tower + Vector3.yAxis * (HEIGHT + TOP) / 2,
		Vector3.new(14, TOP - HEIGHT, 14),
		CREAM
	)
	box(
		site,
		"TowerGlass",
		tower + Vector3.yAxis * (TOP + 4),
		Vector3.new(13, 8, 13),
		GLASS,
		Enum.Material.Glass
	)
	box(site, "TowerRoof", tower + Vector3.yAxis * (TOP + 8.6), Vector3.new(18, 1.4, 18), NAVY)
	local pole = tower + Vector3.yAxis * (TOP + 18)
	cylinder(site, "FlagPole", pole, 18, 0.5, WHITE)
	for index, color in { NAVY, CORAL, GOLD, TEAL } do
		local at = pole + Vector3.new(2.2, 7 - index * 3, 0)
		local flag = box(site, "Flag", at, Vector3.new(3.8, 2.4, 0.2), color, Enum.Material.Fabric)
		flag.CanCollide = false
	end
end

local function buildBoatShowroom(lot: Site, name: string)
	const HEIGHT = 24
	local site = takeFront(lot, math.min(lot.Depth, 56))
	WorldArchitecture.grounds(site)
	buildHall(site, {
		Name = name,
		Height = HEIGHT,
		Wall = WHITE,
		Accent = TEAL,
		Floor = Enum.Material.Marble,
		Terrace = 20,
	})
	lightRoom(site, HEIGHT - 6.2)
	local function display(boat: string, x: number, z: number, turn: number, length: number)
		local rack = Vector3.new(x, 0.5, z)
		local stand = box(site, "BoatStand", rack, Vector3.new(4, 1, length * 0.6), DARK)
		stand.CFrame *= CFrame.Angles(0, math.rad(turn), 0)
		put(site, boat, x, z, turn, if boat == "JetSki" then 1.9 else 2.6)
	end
	display("Speedboat", site.Width * 0.31, 2, 14, 23)
	display("Speedboat", -site.Width * 0.31, 6, -14, 23)
	display("JetSki", -site.Width * 0.36, -site.Depth / 2 + 10, 30, 8)
	display("JetSki", -site.Width * 0.2, -site.Depth / 2 + 10, 30, 8)
	for index = -1, 1 do
		put(site, "ShopCounter", site.Width / 2 - 8 + index * 4.6, -site.Depth / 2 + 9, 180)
	end
	-- Boats on trailers stand out in front, where buyers would drive up.
	for _, x in { -0.36, 0.36 } do
		local foot = -site.Depth / 2 - math.max(site.Gap * 0.5, 9)
		put(site, "BoatTrailer", x * site.Width, foot, 90)
		put(site, "Speedboat", x * site.Width, foot, 90, 2.9)
	end
	WorldArchitecture.driveway(site, 0, 16)
end

-- A long way in can pass another building's door, where planters would block it.
local function pave(site: Site, random: Random)
	const LONGEST_PLANTED = 45
	WorldArchitecture.grounds(site, if site.Gap <= LONGEST_PLANTED then random else nil)
end

local function buildTower(site: Site, name: string, height: number, random: Random)
	const FLOORS_BONUS = 1.25 -- the skyline steps down from downtown to here
	pave(site, random)
	WorldDowntown.buildResidence(site, name, height * FLOORS_BONUS, random, true)
	local x, z = site.Width / 2 - 2.8, site.Depth / 2 - 2.8
	box(
		site,
		"RoomFloor",
		Vector3.new(0, 0.05, 0),
		Vector3.new(x * 2, 0.16, z * 2),
		STONE,
		Enum.Material.Marble
	)
	furnishLounge(site, x, z)
end

local function buildHotel(site: Site, name: string, height: number, random: Random)
	pave(site, random)
	WorldDowntown.buildHotel(site, name, height * 1.4, random)
	local x, z = site.Width / 2 - 2.8, site.Depth / 2 - 2.8
	box(
		site,
		"RoomFloor",
		Vector3.new(0, 0.05, 0),
		Vector3.new(x * 2, 0.16, z * 2),
		STONE,
		Enum.Material.Marble
	)
	furnishLounge(site, x, z)
end

const LOOKS: { WorldKit.Look } = {
	{ Wall = WHITE, Ground = STONE, Trim = Color3.fromRGB(168, 196, 200), Accent = TEAL },
	{ Wall = Color3.fromRGB(240, 212, 196), Ground = WHITE, Trim = WHITE, Accent = CORAL },
	{ Wall = Color3.fromRGB(204, 224, 222), Ground = WHITE, Trim = WHITE, Accent = NAVY },
	{ Wall = CREAM, Ground = STONE, Trim = TEAK, Accent = Color3.fromRGB(120, 146, 104) },
}

local function buildCondos(lot: Site, name: string, use: Use, height: number, random: Random)
	local site = WorldKit.fitSite(lot, 12)
	pave(lot, random)
	local isHousing = use == "Condos"
	local floors = math.clamp(math.round(height / WorldKit.Floor) - 1, 2, 5)
	local look = LOOKS[random:NextInteger(1, #LOOKS)]
	local built = WorldKit.build(site, {
		Ground = "C",
		Upper = if random:NextNumber() < 0.5 then "C" else "B",
		Floors = if isHousing then floors else math.min(floors, 3),
		Garages = 0,
		Look = look,
		HasBalconies = true,
		Awning = if isHousing then nil else "AwningA",
	})
	WorldKit.dressRoof(site, built.Top, random)
	local x, z = site.Width / 2 - 1.8, site.Depth / 2 - 1.8
	box(
		site,
		"RoomFloor",
		Vector3.new(0, 0.05, 0),
		Vector3.new(x * 2, 0.16, z * 2),
		if use == "Gallery" then TEAK else STONE,
		if use == "Gallery" then Enum.Material.WoodPlanks else Enum.Material.Marble
	)
	ROOMS[use](site, x, z)
	lightRoom(site, 7.8)
	local board = Vector3.new(0, 16.4, -site.Depth / 2 - 1.3)
	sign(site, name, board, Vector2.new(math.min(site.Width * 0.5, 26), 2.8), look.Accent, CREAM)
end

-- Whether the ground here is open: within this many studs of the frame's own
-- height, and with nothing standing on it.
local function isOpen(
	field: WorldTerrain.Field,
	frame: CFrame,
	size: Vector2,
	tolerance: number
): boolean
	for _, x in { -0.5, 0, 0.5 } do
		for _, z in { -0.5, 0, 0.5 } do
			local corner = frame * Vector3.new(x * size.X, 0, z * size.Y)
			if math.abs(field.GetHeight(corner.X, corner.Z) - corner.Y) > tolerance then
				return false
			end
		end
	end
	local overlap = OverlapParams.new()
	overlap.FilterDescendantsInstances = { workspace.Terrain }
	overlap.MaxParts = 1
	-- From just off the ground, to meet paths, up past the ceilings of empty rooms.
	const LOW, HIGH = 0.3, 70
	local space = frame + Vector3.yAxis * (LOW + HIGH) / 2
	local reach = Vector3.new(size.X, HIGH - LOW, size.Y)
	return #workspace:GetPartBoundsInBox(space, reach, overlap) == 0
end

local function buildMansion(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	lot: Site,
	index: number,
	random: Random,
	harbor: Instance?
)
	const HOUSE_DEPTH, POOL_DEPTH = 56, 44
	const LONG_DRIVE = 88
	const BEACH_X = -346
	local site = takeFront(lot, math.min(lot.Depth, HOUSE_DEPTH))
	local house = WorldHouses.build(site, "Luxury", index, random)
	site.Model:SetAttribute("HouseStyle", house.Style)
	-- The street may bend away, so each path measures its own way there.
	local function measure(x: number): Site
		return if site.Gap > LONG_DRIVE then site else WorldSuburbs.getFrontage(network, site, x)
	end
	WorldArchitecture.frontWalk(
		measure(house.DoorX),
		house.DoorX,
		6,
		{ Color = STONE, Material = Enum.Material.Pavement }
	)
	WorldArchitecture.driveway(
		measure(house.GarageX),
		house.GarageX,
		18,
		{ Color = Color3.fromRGB(196, 172, 148), Material = Enum.Material.Cobblestone }
	)
	for _, side in { -1, 1 } do
		for distance = 6, math.min(site.Gap - 8, 130), 24 do
			local x = side * (site.Width / 2 + 3)
			local spot = site.Frame * Vector3.new(x, 0, -site.Depth / 2 - distance)
			local foot = Vector3.new(spot.X, field.GetHeight(spot.X, spot.Z), spot.Z)
			if WorldStreetscape.isEmpty(foot + Vector3.yAxis * 6, Vector3.new(5, 9, 5)) then
				WorldPlants.palm(foot, random, site.Model)
			end
		end
	end
	local pool = Vector3.new(0, 0, site.Depth / 2 + 22)
	-- A house on the beach has a raised terrace, as the ground falls away behind it.
	local tolerance = if harbor then 8 else 1.8
	local yard = site.Frame * CFrame.new(pool - Vector3.yAxis)
	if not isOpen(field, yard, Vector2.new(46, POOL_DEPTH - 6), tolerance) then
		return
	end
	local thickness = if harbor then 9 else 3
	box(
		site,
		"PoolTerrace",
		Vector3.new(0, -0.1 - thickness / 2, site.Depth / 2 + POOL_DEPTH / 2),
		Vector3.new(site.Width, thickness, POOL_DEPTH),
		STONE,
		Enum.Material.Pavement
	)
	WorldSuburbs.buildPool(site, pool, Vector2.new(34, 15))
	for _, side in { -1, 1 } do
		put(site, "UmbrellaTable", side * 17, pool.Z + 15, 0, -0.1)
		put(site, "Lounger", side * 6, pool.Z + 15, 180, -0.1)
		local hedgeX = side * (site.Width / 2 + 3)
		for z = site.Depth / 2 + 2, site.Depth / 2 + POOL_DEPTH, 5.4 do
			plant(site, "Hedge", Vector3.new(hedgeX, -1.4, z), 1.7, random)
		end
		plant(site, "RoyalPalm", Vector3.new(side * 25, -0.1, pool.Z + 17), 1.1, random)
	end
	if harbor then
		-- A path crosses the lawn to where the beach begins, and the dock carries on.
		local gate = site.Frame * Vector3.new(0, -0.1, site.Depth / 2 + POOL_DEPTH - 0.5)
		local start = gate
		if gate.X < BEACH_X then
			start = Vector3.new(BEACH_X, WorldHarbor.PromenadeY, gate.Z)
			local ground = createGround("Path")
			ground.Model = site.Model
			layPath(ground, gate, start, 7, STONE)
		end
		const LOW_X, TIP_X = -262, -166
		WorldHarbor.buildPrivateDock(start, LOW_X, TIP_X, harbor)
	end
end

local function buildPavilion(site: Site, random: Random)
	const RADIUS, HEIGHT, COLUMNS = 44, 18, 16
	const LAYERS, RISE = 12, 24
	local up = Vector3.yAxis
	box(
		site,
		"Foundation",
		up * -site.Base / 2,
		Vector3.new(site.Width, site.Base, site.Depth),
		PINK,
		Enum.Material.Brick
	)
	cylinder(site, "PavilionStep", up * 0.2, 0.6, RADIUS * 2 + 12, CREAM, Enum.Material.Concrete)
	local floor =
		cylinder(site, "PavilionFloor", up * 0.6, 0.6, RADIUS * 2 + 4, STONE, Enum.Material.Marble)
	floor.Name = "PavilionFloor"
	cylinder(site, "PavilionInlay", up * 0.64, 0.6, 30, TEAL, Enum.Material.Marble)
	cylinder(site, "PavilionInlay", up * 0.68, 0.6, 24, STONE, Enum.Material.Marble)
	for index = 1, COLUMNS do
		local angle = (index - 0.5) * 2 * math.pi / COLUMNS
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		cylinder(site, "PavilionColumn", out * RADIUS + up * HEIGHT / 2, HEIGHT, 2.6, WHITE)
		cylinder(site, "ColumnBase", out * RADIUS + up * 1.5, 1.6, 3.8, CREAM)
		cylinder(site, "ColumnTop", out * RADIUS + up * (HEIGHT - 0.8), 1.4, 3.8, CREAM)
	end
	cylinder(site, "PavilionBeam", up * (HEIGHT + 1.2), 2.4, RADIUS * 2 + 6, WHITE)
	for layer = 0, LAYERS - 1 do
		-- A dome's outline: steep at the edge, nearly flat at the top.
		local from = layer / LAYERS
		local diameter = (RADIUS * 2 + 14) * math.sqrt(1 - from * from)
		local thickness = RISE / LAYERS
		local y = HEIGHT + 2.4 + (layer + 0.5) * thickness
		local color = ORANGE:Lerp(ROSE, if layer % 2 == 0 then 0 else 0.18)
		cylinder(site, "PavilionRoof", up * y, thickness, diameter, color, Enum.Material.Slate)
	end
	local top = HEIGHT + 2.4 + RISE
	cylinder(site, "Cupola", up * (top + 3), 6, 13, WHITE)
	cylinder(site, "CupolaRoof", up * (top + 7), 2, 17, ORANGE, Enum.Material.Slate)
	cylinder(site, "Finial", up * (top + 13), 10, 0.9, GOLD, Enum.Material.Metal)
	const LAMPS = 8
	for index = 1, LAMPS do
		local angle = index * 2 * math.pi / LAMPS
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local degrees = -math.deg(angle) - 90
		put(site, "CeilingLight", out.X * 28, out.Z * 28, 0, HEIGHT - 6)
		local seat = out * 33
		put(site, if index % 2 == 0 then "PlanterRound" else "Bench", seat.X, seat.Z, degrees, 0.9)
		local cafe = out * 21
		if index % 2 == 0 then
			WorldArchitecture.diningTable(site, cafe + up * 0.9)
		end
	end
	for index = -1, 1 do
		put(site, "ShopCounter", index * 5, 0, 180, 0.98)
	end
	put(site, "Espresso", -4, 0, 180, 4)
	put(site, "CoffeeMachine", 4, 0, 180, 4)

	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local corner = Vector3.new(x * 52, 0, z * 52)
			box(
				site,
				"Lawn",
				corner + up * 0.2,
				Vector3.new(22, 1, 22),
				Color3.fromRGB(104, 146, 66),
				Enum.Material.Grass
			)
			plant(site, "ShadeTree", corner + up * 0.6, 1.2, random)
			for _, offset in { -8, 0, 8 } do
				local edge = corner + Vector3.new(offset, 0.6, -z * 8.6)
				plant(site, "PinkShrub", edge, 0.8, random)
				local other = corner + Vector3.new(-x * 8.6, 0.6, offset)
				plant(site, "Shrub", other, 0.7, random)
			end
			put(site, "StreetLight", x * 37, z * 56, if z == 1 then 0 else 180)
		end
	end
	for _, side in { -1, 1 } do
		local board = Vector3.new(0, HEIGHT + 1.2, side * (RADIUS + 3.4))
		sign(site, "Marina Pavilion", board, Vector2.new(26, 3), NAVY, CREAM, side == 1)
	end
end

--[[
	The walk from the ferry dock through a fountain garden and over Bayfront Drive
	to the pavilion.
]]
local function buildAxis(
	network: WorldRoads.Network,
	parent: Instance,
	streetscape: Instance,
	random: Random
)
	const Z, WIDTH = 1100, 18
	local site = createGround("FerryWalk")
	local y = WorldHarbor.PromenadeY - 0.06
	local _, direction, roadPoint, road = WorldRoads.getRoad(network, Vector2.new(-487, Z))
	if not roadPoint or not road then
		error("Bayfront Drive is missing at the ferry walk")
	end
	local along = Vector3.new(direction.X, 0, direction.Y)
	local across = Vector3.new(-direction.Y, 0, direction.X)
	if across.X < 0 then
		across = -across
	end
	local reach = road.Half + road.Walk
	local curb = roadPoint + across * (reach - 1)
	local fountain = Vector3.new(-338, y, Z)
	local gate = Vector3.new(WorldHarbor.getEdge(Z) - 24, y, Z)
	layPath(site, gate, Vector3.new(curb.X, y, curb.Z), WIDTH, PINK)
	cylinder(
		site,
		"FountainPlaza",
		fountain - Vector3.yAxis * 0.96,
		2,
		64,
		PINK,
		Enum.Material.Brick
	)
	cylinder(
		site,
		"FountainRing",
		fountain - Vector3.yAxis * 0.92,
		2,
		40,
		CREAM,
		Enum.Material.Brick
	)
	cylinder(
		site,
		"FountainRing",
		fountain - Vector3.yAxis * 0.88,
		2,
		34,
		ROSE,
		Enum.Material.Brick
	)
	put(site, "Fountain", fountain.X, fountain.Z, 0, y + 0.1)
	for index = 0, 7 do
		local angle = (index + 0.5) * math.pi / 4
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		-- The walk passes east and west through the two gaps.
		local seat = CFrame.lookAlong(fountain + out * 24, -out)
		WorldProps.place("Bench", seat, site.Model)
		WorldPlants.palm(fountain + out * 36 - Vector3.yAxis * 0.6, random, site.Model)
		for _, turn in { -0.22, 0.22 } do
			local bed = CFrame.Angles(0, turn, 0) * out * 29.4
			local shrub = if turn < 0 then "PinkShrub" else "Shrub"
			WorldPlants.plant(shrub, fountain + bed, 0.8, random, site.Model)
		end
	end
	for x = curb.X + 14, gate.X - 6, 20 do
		if math.abs(x - fountain.X) < 44 then
			continue
		end
		for _, side in { -1, 1 } do
			local foot = Vector3.new(x, y - 0.6, Z + side * (WIDTH / 2 + 4))
			WorldPlants.plant("RoyalPalm", foot, 1.1, random, site.Model)
			local lamp = Vector3.new(x + 10, y - 0.3, Z + side * (WIDTH / 2 + 2))
			WorldStreetscape.buildLamp(lamp, Vector3.zAxis * -side, site.Model)
		end
	end

	-- The crossing: stripes on both sides of the median, which is cut through.
	const REFUGE = 10
	for offset = -road.Half + 4, road.Half - 4, 6 do
		if math.abs(offset) < REFUGE / 2 then
			continue
		end
		local stripe = WorldRoads.createBox(
			"CrosswalkStripe",
			Vector3.new(3.2, 0.1, 14),
			CFrame.lookAlong(roadPoint + across * offset + Vector3.yAxis * 0.06, along),
			WHITE
		)
		stripe.CanCollide = false
		stripe.CastShadow = false
		stripe.Parent = site.Model
	end
	local refuge = WorldRoads.createBox(
		"CrossingRefuge",
		Vector3.new(REFUGE, 1.2, 16),
		CFrame.lookAlong(roadPoint + Vector3.yAxis * 0.2, along),
		STONE
	)
	refuge.Material = Enum.Material.Pavement
	refuge.Parent = site.Model
	local far = roadPoint - across * (reach - 1)
	layPath(
		site,
		Vector3.new(far.X, roadPoint.Y + 0.56, far.Z),
		Vector3.new(-586, y, 1112),
		WIDTH,
		PINK
	)
	site.Model.Parent = parent
	const CLEAR_WIDTH = 15
	local crossing = CFrame.lookAlong(roadPoint, along)
	clearWay(crossing, Vector3.new(reach * 2 + 2, 10, CLEAR_WIDTH))
	-- Shrubs can't be found by their parts, which ignore queries.
	for _, model in streetscape:GetChildren() do
		local spot = if model:IsA("Model")
			then crossing:PointToObjectSpace(model:GetPivot().Position)
			else nil
		if spot and math.abs(spot.X) < reach and math.abs(spot.Z) < CLEAR_WIDTH / 2 + 3 then
			model:Destroy()
		end
	end
end

local function isInDistrict(x: number, z: number): boolean
	-- The districts' wandering borders leave parts of the waterfront out.
	if x > -450 and z > 690 and z < 1560 then
		return true
	end
	local district = WorldLayout.getDistrictAt(Vector2.new(x, z))
	return district ~= nil and district.Name == DISTRICT
end

-- Lawn takes over the bare paving between the lots, and the sand by the seawall.
local function plantLawn()
	const FROM, TO = Vector3.new(-1720, 0, 440), Vector3.new(-228, 16, 1660)
	const WALL_NORTH, WALL_SOUTH = 860, 1304
	const CELL = 16
	local terrain = workspace.Terrain
	local size = Vector3.new(CELL, TO.Y, CELL)
	for x = FROM.X, TO.X - CELL, CELL do
		for z = FROM.Z, TO.Z - CELL, CELL do
			if not isInDistrict(x + CELL / 2, z + CELL / 2) then
				continue
			end
			local corner = Vector3.new(x, 0, z)
			local region = Region3.new(corner, corner + size):ExpandToGrid(4)
			terrain:ReplaceMaterial(region, 4, Enum.Material.Pavement, Enum.Material.Grass)
			if z >= WALL_NORTH and z + CELL <= WALL_SOUTH then
				terrain:ReplaceMaterial(region, 4, Enum.Material.Sand, Enum.Material.Grass)
			end
		end
	end
end

local function plantGardens(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	parent: Instance,
	random: Random
)
	const TREES = { "ShadeTree", "RoyalPalm", "SmallShadeTree", "CoconutPalm" }
	const SHRUBS = { "PinkShrub", "Shrub", "Hedge" }
	const SPACE = 15
	const SPACING, WATERFRONT_X, INLAND_SHARE = 20, -450, 0.6
	for x = -1710, -270, SPACING do
		for z = 460, 1640, SPACING do
			if x < WATERFRONT_X and random:NextNumber() > INLAND_SHARE then
				continue
			end
			local spot = Vector2.new(x, z)
				+ Vector2.new(random:NextNumber(-7, 7), random:NextNumber(-7, 7))
			local height = field.GetHeight(spot.X, spot.Y)
			local foot = Vector3.new(spot.X, height, spot.Y)
			if height < 9.4 or not isInDistrict(spot.X, spot.Y) then
				continue
			end
			if WorldRoads.getRoad(network, spot) < 8 then
				continue
			end
			if not isOpen(field, CFrame.new(foot), Vector2.new(SPACE, SPACE), 1.2) then
				continue
			end
			if random:NextNumber() < 0.6 then
				local tree = TREES[random:NextInteger(1, #TREES)]
				WorldPlants.plant(tree, foot, random:NextNumber(0.9, 1.25), random, parent)
			else
				for _ = 1, 4 do
					local shrub = SHRUBS[random:NextInteger(1, #SHRUBS)]
					local offset =
						Vector3.new(random:NextNumber(-5, 5), 0, random:NextNumber(-5, 5))
					local scale = random:NextNumber(0.7, 1.1)
					WorldPlants.plant(shrub, foot + offset, scale, random, parent)
				end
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

-- Two more places to eat right on the promenade, reached on foot.
local function buildPromenadeCafes(field: WorldTerrain.Field, parent: Instance)
	const CAFES = {
		{ Name = "The Lookout Cafe", X = -372, Z = 846, Accent = TEAL },
		{ Name = "Coral Room", X = -318, Z = 1262, Accent = ORANGE },
	}
	for index, cafe in CAFES do
		local site = createGround(cafe.Name)
		local floor = field.GetHeight(cafe.X, cafe.Z) + 0.6
		-- Its back, where the deck goes, is to the water.
		site.Frame = CFrame.lookAlong(Vector3.new(cafe.X, floor, cafe.Z), -Vector3.xAxis)
		site.Width, site.Depth, site.Base = 44, 32, 3
		WorldArchitecture.grounds(site)
		buildHall(site, {
			Name = cafe.Name,
			Height = 14,
			Wall = WHITE,
			Accent = cafe.Accent,
			Floor = Enum.Material.WoodPlanks,
			Terrace = 16,
		})
		furnishDining(site, site.Width / 2 - 1.2, site.Depth / 2 - 1.2)
		lightRoom(site, 7.8)
		site.Model:SetAttribute("ReservedFor", "Restaurant")
		WorldSites.finish(site, `MAR-P{index}`, "Restaurant", true, parent)
	end
end

local Module = {}

Module.buildHall = buildHall
Module.buildMansion = buildMansion
Module.buildTower = buildTower
Module.furnishDining = furnishDining
Module.furnishLounge = furnishLounge
Module.furnishShop = furnishShop
Module.isOpen = isOpen
Module.lightRoom = lightRoom

--[[
	Replaces the Marina District's plain blocks, the pavilion's block, and the
	marina's ferry dock. Run after the terrain, the city massing, and the landmarks.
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
		error("The city massing has no Marina District")
	end
	local random = Random.new(SEED)
	local harbor = createFolder("Harbor", folder)
	WorldHarbor.build(harbor, random)
	plantLawn()
	task.wait()

	local pavilion = WorldSites.takeLandmark(field, network, landmarks, "MarinaPavilion")
	WorldArchitecture.frontWalk(pavilion, 0, 16, { Color = PINK, Material = Enum.Material.Brick })
	buildPavilion(pavilion, random)
	WorldSites.finish(pavilion, "MAR-L1", "Pavilion", false, landmarks)

	local counts: { [string]: number? } = {}
	local mansions = {}
	for index, lot in WorldSites.takeLots(folder, CENTER, 1300) do
		local use = USES[(index - 1) % #USES + 1]
		local count = (counts[use] or 0) + 1
		counts[use] = count
		local name = NAMES[use][(count - 1) % #NAMES[use] + 1]
		local site = WorldSites.createLotSite(field, network, lot, name, FARTHEST_STREET)
		local height = lot.Size.Y
		if use == "Restaurant" then
			buildRestaurant(site, name, random)
		elseif use == "YachtClub" then
			buildYachtClub(site, name, random)
		elseif use == "BoatShowroom" then
			buildBoatShowroom(site, name)
		elseif use == "Hotel" then
			buildHotel(site, name, height, random)
		elseif use == "Tower" then
			buildTower(site, name, height, random)
		elseif use == "Mansion" then
			table.insert(mansions, { Site = site, Index = index, Count = count })
		else
			buildCondos(site, name, use :: Use, height, random)
		end
		site.Model:SetAttribute("ReservedFor", RESERVED_FOR[use])
		WorldSites.finish(site, string.format("MAR-%03d", index), use, true, folder)
		task.wait()
	end
	-- Gardens only go where there is room, so every other lot has to stand first.
	for _, mansion in mansions do
		local mansionHarbor = if DOCK_LOTS[mansion.Index] then harbor else nil
		buildMansion(field, network, mansion.Site, mansion.Count, random, mansionHarbor)
	end
	buildPromenadeCafes(field, folder)

	WorldCommercial.fillParking(parking, DISTRICT, random, WorldProps.car)
	local streetscape = createFolder("Streetscape", folder)
	WorldStreetscape.build(network, DISTRICT, SEED, streetscape)
	buildAxis(network, folder, streetscape, random)
	local links = createGround("PromenadeLinks")
	local y = WorldHarbor.PromenadeY - 0.06
	layPath(links, Vector3.new(-324, y, 922), Vector3.new(-258, y, 922), 14, PINK)
	clearWay(CFrame.new(-256, y, 922), Vector3.new(12, 10, 14))
	layPath(links, Vector3.new(-530, y, 1406), Vector3.new(-346, y, 1406), 12, PINK)
	links.Model.Parent = folder
	plantGardens(field, network, createFolder("Gardens", folder), random)
	WorldInfill.build(field, network, DISTRICT, SEED, createFolder("Infill", folder), {
		AvoidsYards = true,
	})
end

return Module

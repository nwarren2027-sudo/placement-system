--!strict

--[[
	Solmare Beach: oceanfront hotels and condo towers, the Neon Mile's clubs, shops and
	cafes, bayside villas, and side-street homes, lined up along the island's roads.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldCommercial = require("./WorldCommercial")
const WorldDeco = require("./WorldDeco")
const WorldDowntown = require("./WorldDowntown")
const WorldHouses = require("./WorldHouses")
const WorldIslandKit = require("./WorldIslandKit")
const WorldInfill = require("./WorldInfill")
const WorldKit = require("./WorldKit")
const WorldLayout = require("./WorldLayout")
const WorldMarina = require("./WorldMarina")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")
const WorldSeaside = require("./WorldSeaside")
const WorldSites = require("./WorldSites")
const WorldStreetscape = require("./WorldStreetscape")
const WorldSuburbs = require("./WorldSuburbs")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site
type Use =
	"Condos"
	| "Hotel"
	| "Inn"
	| "Apartments"
	| "Shop"
	| "Cafe"
	| "Nightclub"
	| "Bar"
	| "Theater"
	| "House"
	| "Cottage"
	| "Villa"
	| "Garage"
	| "Parking"
	| "GrandHotel"
-- Yard is kept clear behind the building, and Side is the room between neighbors.
type LotSpec = { Width: number, Depth: number, Setback: number, Yard: number, Side: number }
type Neighborhood = "North Shores" | "Palmetto Row" | "Neon Mile" | "Coral Village" | "Southwind"

const DISTRICT = "SolmareBeach"
const SEED = 1112
-- Buildings that need a certain spot, or too wide a one to be left to chance.
const ANCHORS: { { Use: Use, IsOceanfront: boolean, Z: number } } = {
	{ Use = "GrandHotel", IsOceanfront = true, Z = 115 },
	{ Use = "Garage", IsOceanfront = false, Z = -315 },
	{ Use = "Garage", IsOceanfront = false, Z = 480 },
	{ Use = "Parking", IsOceanfront = true, Z = 480 },
	{ Use = "Parking", IsOceanfront = true, Z = -1200 },
	{ Use = "Parking", IsOceanfront = true, Z = 1350 },
}

const STONE = Color3.fromRGB(214, 206, 192)
const MARBLE = Color3.fromRGB(230, 224, 214)
const CREAM = Color3.fromRGB(250, 240, 220)

const SPECS: { [Use]: LotSpec } = {
	Condos = { Width = 84, Depth = 66, Setback = 22, Yard = 40, Side = 24 },
	Hotel = { Width = 75, Depth = 60, Setback = 18, Yard = 34, Side = 14 },
	Inn = { Width = 60, Depth = 45, Setback = 14, Yard = 6, Side = 12 },
	Apartments = { Width = 60, Depth = 45, Setback = 12, Yard = 10, Side = 14 },
	Shop = { Width = 45, Depth = 45, Setback = 7, Yard = 4, Side = 8 },
	Cafe = { Width = 45, Depth = 45, Setback = 15, Yard = 4, Side = 8 },
	Nightclub = { Width = 60, Depth = 60, Setback = 11, Yard = 4, Side = 10 },
	Bar = { Width = 45, Depth = 45, Setback = 11, Yard = 4, Side = 8 },
	Theater = { Width = 75, Depth = 60, Setback = 11, Yard = 4, Side = 10 },
	House = { Width = 50, Depth = 34, Setback = 22, Yard = 18, Side = 18 },
	Cottage = { Width = 34, Depth = 30, Setback = 18, Yard = 12, Side = 14 },
	Villa = { Width = 74, Depth = 44, Setback = 24, Yard = 44, Side = 20 },
	Garage = { Width = 110, Depth = 84, Setback = 9, Yard = 4, Side = 12 },
	Parking = { Width = 120, Depth = 84, Setback = 12, Yard = 0, Side = 10 },
	GrandHotel = { Width = 210, Depth = 84, Setback = 36, Yard = 76, Side = 64 },
}

-- What each side of each road is lined with, in order and over again.
const OCEANFRONT: { [Neighborhood]: { Use } } = {
	["North Shores"] = { "Condos", "Hotel", "Condos", "Condos", "Parking" },
	["Palmetto Row"] = { "Hotel", "Hotel", "Cafe", "Condos", "Hotel", "Parking" },
	["Neon Mile"] = { "Hotel", "Cafe", "Hotel", "Hotel", "Bar", "Parking" },
	["Coral Village"] = { "Hotel", "Cafe", "Hotel", "Parking", "Hotel", "Shop" },
	Southwind = { "Condos", "Hotel", "Condos" },
}
const AVENUE: { [Neighborhood]: { Use } } = {
	["North Shores"] = { "House", "Cottage", "Apartments", "House" },
	["Palmetto Row"] = { "Apartments", "Shop", "Inn", "Cafe", "Shop", "Apartments" },
	["Neon Mile"] = {
		"Nightclub",
		"Shop",
		"Bar",
		"Cafe",
		"Theater",
		"Shop",
		"Inn",
		"Nightclub",
		"Cafe",
	},
	["Coral Village"] = { "Shop", "Cafe", "Shop", "Inn", "Apartments", "Shop" },
	Southwind = { "Cottage", "House", "Apartments" },
}
const BAYSIDE: { [Neighborhood]: { Use } } = {
	["North Shores"] = { "House", "Cottage" },
	["Palmetto Row"] = { "Apartments", "House", "Cottage" },
	["Neon Mile"] = { "Apartments", "Shop", "Apartments" },
	["Coral Village"] = { "Cottage", "Apartments", "House" },
	Southwind = { "House", "Cottage" },
}
const BAYFRONT: { Use } = { "Villa", "Villa", "House", "Cottage" }
const LINKS: { Use } = { "Shop", "Cafe", "Apartments", "Inn" }
const STREETS: { Use } = { "Apartments", "House", "Inn", "Cottage" }

const NAMES: { [Use]: { string } } = {
	Condos = {
		"Oceana Tower",
		"The Palisade",
		"Solmare Surfside",
		"Azure Point",
		"The Breakers Residences",
		"Marea Condominiums",
		"Skyline Beach House",
		"The Horizon",
		"Costa Clara",
		"Seabreeze Tower",
	},
	Hotel = {
		"The Flamingo Crest",
		"Hotel Marisma",
		"The Coralline",
		"The Starlite Shore",
		"Hotel Sirena",
		"The Pelican House",
		"The Tidewater",
		"Hotel Solana",
		"The Seafoam",
		"The Avalon Palms",
		"Hotel Mirador",
		"The Sandcastle",
		"The Driftway",
		"Hotel Paloma",
		"The Moonlight",
		"Casa Bonita Hotel",
		"The Lido Royale",
		"Hotel Bahia",
	},
	Inn = {
		"The Little Heron",
		"Coco Inn",
		"The Mango House",
		"Palmetto Inn",
		"The Sundial",
		"Papaya Suites",
		"The Hibiscus",
		"Beachcomber Inn",
	},
	Apartments = {
		"Coral Court",
		"Bayview Flats",
		"The Lanai",
		"Lagoon House",
		"Dolphin Arms",
		"Sea Grape Apartments",
		"The Veranda",
		"Bougainvillea Court",
		"Tern House",
		"Gulfstream Flats",
	},
	Shop = {
		"Tidal Surf Co.",
		"Sunny's Swimwear",
		"Beach Market",
		"Shoreline Pharmacy",
		"Retro Records",
		"Sol Boutique",
		"Bay Bikes",
		"Island Jewelers",
		"Flip & Flop",
		"Coral Books",
		"Vista Eyewear",
		"The Gift Shell",
		"Neon Threads",
		"Palm Print Studio",
	},
	Cafe = {
		"Cafe Brisa",
		"The Salty Spoon",
		"Mango Mama's",
		"Pier Side Pizza",
		"La Ola Cantina",
		"Sunrise Diner",
		"Coconut Creamery",
		"The Conch Shack",
		"Cortadito Corner",
		"Blue Marlin Grill",
	},
	Nightclub = { "Club Voltaje", "Pulse 88", "Midnight Tide", "Electra" },
	Bar = { "The Neon Parrot", "Rumba Room", "Low Tide Lounge", "The Tiki Torch" },
	Theater = { "The Coral Theatre", "The Bijou Beach" },
	House = { "House" },
	Cottage = { "Cottage" },
	Villa = {
		"Villa Serena",
		"Casa del Sol",
		"Villa Perla",
		"The Boathouse",
		"Casa Laguna",
		"Villa Oriana",
		"Palm Cay House",
		"Villa Bonaire",
	},
	Garage = { "Lagoon Garage", "Bay Street Garage" },
	Parking = { "Beach Parking" },
	GrandHotel = { "Beach Grand Hotel" },
}
const RESERVED_FOR: { [Use]: string? } = {
	Condos = "PlayerHousing",
	Apartments = "PlayerHousing",
	House = "PlayerHousing",
	Cottage = "PlayerHousing",
	Villa = "PlayerHousing",
	Hotel = "Hotel",
	Inn = "Hotel",
	GrandHotel = "Hotel",
	Shop = "Retail",
	Cafe = "Restaurant",
	Nightclub = "Nightclub",
	Bar = "Nightclub",
	Theater = "Entertainment",
}

local box = WorldArchitecture.box
local sign = WorldArchitecture.sign

local function flatten(point: Vector3): Vector2
	return Vector2.new(point.X, point.Z)
end

local function createFolder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function getNeighborhood(z: number): Neighborhood
	if z < -1350 then
		return "North Shores"
	elseif z < -450 then
		return "Palmetto Row"
	elseif z < 600 then
		return "Neon Mile"
	elseif z < 1650 then
		return "Coral Village"
	end
	return "Southwind"
end

-- What lines this side of a road here, or nil where nothing should.
local function getProgram(road: WorldRoads.Road, point: Vector3, outward: Vector3): { Use }?
	local neighborhood = getNeighborhood(point.Z)
	if road.Name == "OceanBoulevard" then
		-- The beach has the other side, and the ferry walk and the park both ends.
		return if outward.X < -0.6 then OCEANFRONT[neighborhood :: Neighborhood] else nil
	elseif road.Name == "BaysideRoad" then
		return if outward.X < 0 then BAYFRONT else BAYSIDE[neighborhood :: Neighborhood]
	elseif road.Name:find("^CoralAvenue") then
		return AVENUE[neighborhood :: Neighborhood]
	elseif road.Name:find("^Beach%a+Link$") then
		return LINKS
	end
	for _, street in WorldLayout.BeachStreets do
		if street.Name == road.Name then
			return STREETS
		end
	end
	return nil
end

local function getSpot(road: WorldRoads.Road, index: number, side: number): (Vector3, Vector3)
	local outward = road.Sides[index] * side
	return road.Points[index] + outward * (road.Half + road.Walk), outward
end

local function layRoomFloor(site: Site)
	box(
		site,
		"RoomFloor",
		Vector3.new(0, 0.05, 0),
		Vector3.new(site.Width - 3.6, 0.16, site.Depth - 3.6),
		MARBLE,
		Enum.Material.Marble
	)
end

-- A pool behind the building, with loungers and palms around it.
local function buildPoolYard(site: Site, random: Random)
	local pool = Vector3.new(0, 0, site.Depth / 2 + 17)
	WorldSuburbs.buildPool(site, pool, Vector2.new(38, 14))
	for _, side in { -1, 1 } do
		local table = CFrame.new(side * 31, -1.2, pool.Z)
		WorldProps.place("UmbrellaTable", site.Frame * table, site.Model)
		for _, z in { -10, 11 } do
			local foot = site.Frame * Vector3.new(side * 31, -1.4, pool.Z + z)
			WorldPlants.palm(foot, random, site.Model)
		end
	end
end

local function buildShop(lot: Site, name: string, use: Use, random: Random)
	const AWNINGS = { "AwningA", "AwningB", "AwningC" }
	const STYLES = { "B", "D", "B", "C" }
	local site = WorldKit.fitSite(lot, 0)
	local isHousing = use == "Apartments"
	WorldArchitecture.grounds(lot, random)
	local look = WorldDeco.getLook(random:NextInteger(1, WorldDeco.PaletteCount))
	local built = WorldKit.build(site, {
		Ground = "C",
		Upper = STYLES[random:NextInteger(1, #STYLES)] :: WorldKit.Style,
		Floors = if isHousing then random:NextInteger(2, 4) else random:NextInteger(0, 2),
		Garages = 0,
		Look = look,
		HasBalconies = isHousing,
		Awning = if isHousing then nil else AWNINGS[random:NextInteger(1, 3)] :: any,
	})
	WorldKit.dressRoof(site, built.Top, random)
	layRoomFloor(site)
	local x, z = site.Width / 2 - 1.8, site.Depth / 2 - 1.8
	if isHousing then
		WorldMarina.furnishLounge(site, x, z)
	elseif use == "Cafe" then
		WorldMarina.furnishDining(site, x, z)
		for _, side in { -1, 1 } do
			local table = CFrame.new(side * 15, 0, -site.Depth / 2 - 7)
			WorldProps.place("UmbrellaTable", site.Frame * table, site.Model)
		end
	else
		WorldMarina.furnishShop(site, x, z)
	end
	WorldMarina.lightRoom(site, 7.8)
	local y = if built.Top > WorldKit.Floor then WorldKit.Floor + 1.6 else 13.4
	local board = Vector3.new(0, y, -site.Depth / 2 - 1.4)
	const LONGEST = 30
	local size = Vector2.new(math.min(site.Width * 0.72, LONGEST), 3)
	sign(site, name, board, size, look.Accent, CREAM)
end

local function buildHome(
	network: WorldRoads.Network,
	site: Site,
	tier: WorldHouses.Tier,
	choice: number,
	random: Random
)
	local house = WorldHouses.build(site, tier, choice, random)
	site.Model:SetAttribute("HouseStyle", house.Style)
	WorldArchitecture.frontWalk(
		WorldSuburbs.getFrontage(network, site, house.DoorX),
		house.DoorX,
		4,
		{ Color = STONE, Material = Enum.Material.Pavement }
	)
	WorldArchitecture.driveway(
		WorldSuburbs.getFrontage(network, site, house.GarageX),
		house.GarageX,
		12,
		{ Color = Color3.fromRGB(206, 198, 184), Material = Enum.Material.Concrete }
	)
	-- A palm on the side of the lawn that the driveway leaves free.
	local side = if house.GarageX > 0 then -1 else 1
	local foot = site.Frame * Vector3.new(side * (site.Width / 2 - 2), -1.2, -site.Depth / 2 - 10)
	WorldPlants.palm(foot, random, site.Model)
end

local function build(
	network: WorldRoads.Network,
	field: WorldTerrain.Field,
	site: Site,
	use: Use,
	name: string,
	count: number,
	random: Random
)
	if use == "Condos" then
		WorldMarina.buildTower(site, name, random:NextInteger(9, 15) * 10, random)
		buildPoolYard(site, random)
	elseif use == "Hotel" then
		WorldDeco.buildHotel(site, name, random:NextInteger(3, 6), count % 3 + 1, random)
		buildPoolYard(site, random)
	elseif use == "Inn" then
		WorldDeco.buildHotel(site, name, random:NextInteger(2, 3), (count + 1) % 3 + 1, random)
	elseif use == "Nightclub" or use == "Bar" or use == "Theater" then
		WorldDeco.buildClub(site, name, use :: WorldDeco.ClubKind, random)
	elseif use == "House" then
		-- Mostly the stucco design, with a shingled one now and then.
		const STUCCO, SHINGLED = 3, 2
		local design = if count % 4 == 0 then SHINGLED else STUCCO
		buildHome(network, site, "Middle", design, random)
	elseif use == "Cottage" then
		buildHome(network, site, "Affordable", count, random)
	elseif use == "Villa" then
		WorldMarina.buildMansion(field, network, site, count, random)
	elseif use == "Garage" then
		WorldArchitecture.grounds(site)
		WorldDowntown.buildGarage(site, name)
		WorldArchitecture.driveway(site, 0, 24)
	elseif use == "GrandHotel" then
		WorldDeco.buildGrandHotel(site, name, random)
	else
		buildShop(site, name, use, random)
	end
end

-- Lawn takes over the paving between the lots, and sand the strip by the beach.
local function plantLawn(network: WorldRoads.Network)
	const CELL = 64
	local terrain = workspace.Terrain
	for x = 1408, 2688 - CELL, CELL do
		for z = -2560, 2624, CELL do
			local corner = Vector3.new(x, 0, z)
			local region = Region3.new(corner, corner + Vector3.new(CELL, 16, CELL))
			terrain:ReplaceMaterial(region, 4, Enum.Material.Pavement, Enum.Material.Grass)
		end
	end
	-- Street corners stay paved, where the ground shows between the sidewalks.
	const TILE, CORNER = 4, 52
	for _, road in network.Roads do
		if road.Class ~= "Arterial" and road.Class ~= "Local" then
			continue
		end
		for _, finish in { road.Points[1], road.Points[#road.Points] } do
			if not WorldLayout.isInDistrict(flatten(finish), DISTRICT) then
				continue
			end
			local base = Vector3.new(finish.X // TILE * TILE, 0, finish.Z // TILE * TILE)
			for x = -CORNER, CORNER, TILE do
				for z = -CORNER, CORNER, TILE do
					local corner = base + Vector3.new(x, 0, z)
					local middle = Vector2.new(corner.X + TILE / 2, corner.Z + TILE / 2)
					if WorldRoads.getRoad(network, middle) < 0 then
						local region = Region3.new(corner, corner + Vector3.new(TILE, 16, TILE))
						terrain:ReplaceMaterial(
							region,
							TILE,
							Enum.Material.Grass,
							Enum.Material.Pavement
						)
					end
				end
			end
		end
	end
	const STRIP, INNER = 8, 26
	for x = 2160, 2520, STRIP do
		for z = -1904, 1864, STRIP do
			local edge, _, roadPoint, road =
				WorldRoads.getRoad(network, Vector2.new(x + STRIP / 2, z + STRIP / 2))
			local isBeach = road ~= nil
				and roadPoint ~= nil
				and road.Name == "OceanBoulevard"
				and x > roadPoint.X
				and edge > INNER
			if not isBeach then
				continue
			end
			local corner = Vector3.new(x, 0, z)
			local region = Region3.new(corner, corner + Vector3.new(STRIP, 16, STRIP))
			terrain:ReplaceMaterial(region, 4, Enum.Material.Grass, Enum.Material.Sand)
		end
	end
end

local function isReserved(point: Vector2, margin: number): boolean
	for _, rect in WorldSeaside.Reserved do
		local offset = point - rect.Center
		if
			math.abs(offset.X) < rect.HalfWidth + margin
			and math.abs(offset.Y) < rect.HalfDepth + margin
		then
			return true
		end
	end
	return false
end

local function plantGardens(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	parent: Instance,
	random: Random
)
	const SPACING, SPACE = 23, 13
	const TREES = { "RoyalPalm", "CoconutPalm", "ShadeTree", "DatePalm", "SmallShadeTree" }
	const SHRUBS = { "PinkShrub", "Shrub", "Hedge", "PinkShrub" }
	for x = 1470, 2230, SPACING do
		for z = -2380, 2280, SPACING do
			local spot = Vector2.new(x + random:NextNumber(-7, 7), z + random:NextNumber(-7, 7))
			local height = field.GetHeight(spot.X, spot.Y)
			local edge, _, roadPoint, road = WorldRoads.getRoad(network, spot)
			local isSeaward = road ~= nil
				and roadPoint ~= nil
				and road.Name == "OceanBoulevard"
				and spot.X > roadPoint.X
			if height < 8.6 or edge < 8 or isSeaward or isReserved(spot, 4) then
				continue
			end
			local foot = Vector3.new(spot.X, height, spot.Y)
			local ground = CFrame.new(foot)
			if not WorldMarina.isOpen(field, ground, Vector2.new(SPACE, SPACE), 1.5) then
				continue
			end
			if random:NextNumber() < 0.55 then
				local tree = TREES[random:NextInteger(1, #TREES)]
				local scale = random:NextNumber(0.9, 1.25) * if tree == "DatePalm" then 0.8 else 1
				WorldPlants.plant(tree, foot, scale, random, parent)
			else
				for _ = 1, 3 do
					local shrub = SHRUBS[random:NextInteger(1, #SHRUBS)]
					local offset =
						Vector3.new(random:NextNumber(-5, 5), 0, random:NextNumber(-5, 5))
					WorldPlants.plant(
						shrub,
						foot + offset,
						random:NextNumber(0.7, 1),
						random,
						parent
					)
				end
			end
		end
	end
end

-- From the foot of a villa's garden to water deep enough for a yacht.
local function buildVillaDock(
	field: WorldTerrain.Field,
	center: Vector2,
	outward: Vector3,
	parent: Instance
)
	local spec = SPECS["Villa" :: Use]
	local out = flatten(outward)
	local from = center + out * (spec.Depth / 2 + spec.Yard)
	WorldIslandKit.buildHomeDock(field, from, outward, parent)
end

local Module = {}

--[[
	Replaces the island's plain blocks and the Beach Grand Hotel's block. Run after
	the terrain, the city massing, and the landmarks.
]]
function Module.buildAsync(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	districts: Instance,
	landmarks: Instance,
	parking: Instance
)
	local folder = districts:FindFirstChild(DISTRICT)
	local grandBlock = landmarks:FindFirstChild("BeachGrandHotel")
	if not folder or not grandBlock then
		error("The city massing has no Solmare Beach")
	end
	local random = Random.new(SEED)
	-- The planned blocks only hold the island's place in the city layout: these lots
	-- follow the streets, which were added after it.
	WorldSites.takeLots(folder, Vector2.zero, 1)
	grandBlock:Destroy()
	plantLawn(network)
	local seaside = createFolder("Seaside", folder)
	WorldSeaside.build(field, network, seaside)
	task.wait()

	local taken = table.clone(WorldSeaside.Reserved)
	local counts: { [string]: number? } = {}
	local built = 0

	-- Takes the lot here when nothing is in its way.
	local function tryLot(curb: Vector3, outward: Vector3, use: Use): Vector2?
		const LOWEST = 9.2
		const BEND_ROOM = 0.03 -- studs for each stud of width, as roads curve
		local spec = SPECS[use]
		local out = flatten(outward)
		local front = flatten(curb) + out * spec.Width * BEND_ROOM
		local right = Vector2.new(out.Y, -out.X)
		local depth = spec.Setback + spec.Depth + spec.Yard
		local rect: WorldSuburbs.Rect = {
			Center = front + out * (depth / 2 + 0.5),
			Right = right,
			HalfWidth = (spec.Width + spec.Side) / 2,
			HalfDepth = depth / 2,
		}
		for x = -1, 1, 0.25 do
			for z = -1, 1, 0.25 do
				local point = rect.Center
					+ right * x * spec.Width / 2
					+ out * z * (rect.HalfDepth - 0.5)
				-- A villa's garden may run down to the shore.
				local isGarden = use == "Villa"
					and (z + 1) / 2 * depth > spec.Setback + spec.Depth + 4
				if field.GetHeight(point.X, point.Y) < (if isGarden then 3 else LOWEST) then
					return nil
				end
				if WorldRoads.getRoad(network, point) < 0.3 then
					return nil
				end
			end
		end
		for _, other in taken do
			if WorldSuburbs.overlaps(rect, other) then
				return nil
			end
		end
		table.insert(taken, rect)
		return front + out * (spec.Setback + spec.Depth / 2)
	end

	local function finishLot(road: WorldRoads.Road, center: Vector2, outward: Vector3, use: Use)
		const FARTHEST_CURB = 60
		local count = (counts[use] or 0) + 1
		counts[use] = count
		local spec = SPECS[use]
		if use == "Parking" then
			local _, direction, roadPoint = WorldRoads.getRoad(network, center)
			if roadPoint then
				local size = Vector2.new(spec.Depth, spec.Width)
				local curb = roadPoint + outward * road.Half
				WorldRoads.buildParkingLot(field, center, size, direction, curb, parking)
			end
			return
		end
		built += 1
		local name = NAMES[use][(count - 1) % #NAMES[use] + 1]
		local size = Vector3.new(spec.Width, 1, spec.Depth)
		local site =
			WorldSites.createSite(field, network, center, size, -outward, name, FARTHEST_CURB)
		build(network, field, site, use, name, count, random)
		-- Not every villa has a boat.
		if use == "Villa" and count % 2 == 1 then
			buildVillaDock(field, center, outward, seaside)
		end
		site.Model:SetAttribute("ReservedFor", RESERVED_FOR[use])
		site.Model:SetAttribute("Neighborhood", getNeighborhood(center.Y))
		site.Model:SetAttribute("Street", road.Name)
		WorldSites.finish(site, string.format("BCH-%03d", built), use, true, folder)
		task.wait()
	end

	local function lineRoad(road: WorldRoads.Road, side: number)
		const STEP = 6 -- studs between road points
		const PATIENCE = 14 -- road points
		local index, turn, misses = 3, 0, 0
		while index < #road.Points - 2 do
			local curb, outward = getSpot(road, index, side)
			local program = getProgram(road, curb, outward)
			local center: Vector2?, chosen: Use? = nil, nil
			if program then
				local use = program[turn % #program + 1] :: any
				center = tryLot(curb, outward, use)
				misses += 1
				if center then
					chosen = use
				end
				-- A use that won't fit along here gives way to the next one.
				if center or misses >= PATIENCE then
					turn += 1
					misses = 0
				end
			end
			if center and chosen then
				finishLot(road, center, outward, chosen)
				local spec = SPECS[chosen]
				index += math.max((spec.Width + spec.Side) // (STEP * 2), 1)
			else
				index += 1
			end
		end
	end

	local roads: { [string]: WorldRoads.Road? } = {}
	for _, road in network.Roads do
		roads[road.Name] = road
	end
	local ocean = roads.OceanBoulevard
	local bayside = roads.BaysideRoad
	if not ocean or not bayside then
		error("Solmare Beach has no boulevard or bayside road")
	end
	for _, anchor in ANCHORS do
		local road = if anchor.IsOceanfront then ocean else bayside
		for index, point in road.Points do
			if math.abs(point.Z - anchor.Z) < 3.1 then
				-- Both lots are inland: west of the boulevard, and east of the bay's road.
				local side = if anchor.IsOceanfront then 1 else -1
				local curb, outward = getSpot(road, index, side)
				local center = tryLot(curb, outward, anchor.Use)
				if not center then
					error(`The {anchor.Use} doesn't fit at {curb}`)
				end
				finishLot(road, center, outward, anchor.Use)
				break
			end
		end
	end
	-- The main roads choose first, so that corners belong to them.
	local order = { ocean }
	for _, name in { "Center", "Upper", "Lower", "North", "South" } do
		local avenue = roads[`CoralAvenue{name}`]
		if avenue then
			table.insert(order, avenue)
		end
	end
	table.insert(order, bayside)
	for _, name in { "Mid", "Plaza", "North", "South" } do
		local link = roads[`Beach{name}Link`]
		if link then
			table.insert(order, link)
		end
	end
	for _, street in WorldLayout.BeachStreets do
		local road = roads[street.Name]
		if road and not table.find(order, road) then
			table.insert(order, road)
		end
	end
	for _, road in order do
		for _, side in { 1, -1 } do
			lineRoad(road, side)
		end
	end

	WorldCommercial.fillParking(parking, DISTRICT, random, WorldProps.car)
	WorldStreetscape.build(network, DISTRICT, SEED, createFolder("Streetscape", folder))
	task.wait()
	local infill = createFolder("Infill", folder)
	WorldInfill.build(field, network, DISTRICT, SEED, infill, { AvoidsYards = true })
	for _, pad in infill:GetChildren() do
		if pad:IsA("Model") then
			local spot = flatten(pad:GetPivot().Position)
			local _, _, roadPoint, road = WorldRoads.getRoad(network, spot)
			const NORTH_ROAD_Z = -2270
			local isOnBeach = not road
				or spot.Y < NORTH_ROAD_Z
				or (road.Name == "OceanBoulevard" and roadPoint and spot.X > roadPoint.X)
			if isOnBeach or isReserved(spot, 20) then
				pad:Destroy()
			end
		end
	end
	task.wait()
	plantGardens(field, network, createFolder("Gardens", folder), random)
end

return Module

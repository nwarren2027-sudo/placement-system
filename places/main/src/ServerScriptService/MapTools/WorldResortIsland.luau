--!strict

--[[
	Coral Palm Resort: a hotel facing its pool garden and a wide south beach, huts over
	the water to the west, and garden casitas to the east.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldHarbor = require("./WorldHarbor")
const WorldHouses = require("./WorldHouses")
const WorldIslandKit = require("./WorldIslandKit")
const WorldKit = require("./WorldKit")
const WorldMarina = require("./WorldMarina")
const WorldPlants = require("./WorldPlants")
const WorldSuburbs = require("./WorldSuburbs")
const WorldTerrain = require("./WorldTerrain")

type Field = WorldTerrain.Field
type Site = WorldArchitecture.Site
type Path = WorldIslandKit.Path

const SEED = 1302
const CENTER = Vector2.new(1040, -2670)
const DOCK_Y = 6
const PIER_Y = 8
const HOTEL = Vector2.new(1040, -2780)
const POOL = Vector2.new(1040, -2668)
const POOL_LOOP = Vector2.new(82, 48)
const CASITAS = 6

const CORAL: WorldArchitecture.Surface = {
	Color = Color3.fromRGB(226, 190, 164),
	Material = Enum.Material.Cobblestone,
}
const SHELL: WorldArchitecture.Surface = {
	Color = Color3.fromRGB(232, 216, 184),
	Material = Enum.Material.Pavement,
}
const CLAY = Color3.fromRGB(190, 98, 66)
const CREAM = Color3.fromRGB(246, 230, 204)
const TEAL = Color3.fromRGB(20, 96, 104)
const WHITE = Color3.fromRGB(246, 244, 238)
const TEAK = Color3.fromRGB(166, 126, 88)

local box = WorldArchitecture.box

local Module = {}

Module.Name = "ResortIsland"
Module.Pads = {} :: { WorldTerrain.Pad }

local function createLoop(): { Vector2 }
	local points = {}
	for degrees = 0, 330, 30 do
		local angle = math.rad(degrees)
		local offset = Vector2.new(math.cos(angle), math.sin(angle)) * POOL_LOOP
		table.insert(points, POOL + offset)
	end
	return points
end

function Module.planPaths(field: Field): { Path }
	local function walk(
		name: string,
		points: { Vector2 },
		width: number,
		ending: number?
	): WorldIslandKit.PathSpec
		return { Name = name, Points = points, Width = width, Surface = SHELL, EndY = ending }
	end
	return WorldIslandKit.planPaths(field, {
		{
			Name = "PoolLoop",
			Points = createLoop(),
			Width = 11,
			Surface = CORAL,
			IsClosed = true,
		},
		walk("ArrivalWalk", { Vector2.new(1040, -2622), Vector2.new(1040, -2468) }, 16, DOCK_Y),
		walk("HotelWalk", { Vector2.new(1040, -2714), Vector2.new(1040, -2760) }, 22),
		walk("LagoonWalk", {
			Vector2.new(960, -2666),
			Vector2.new(900, -2650),
			Vector2.new(850, -2668),
			Vector2.new(800, -2660),
		}, 10, PIER_Y),
		walk("GardenWalk", {
			Vector2.new(1120, -2672),
			Vector2.new(1160, -2690),
			Vector2.new(1196, -2740),
			Vector2.new(1180, -2790),
		}, 9),
		walk("CasitaWalk", {
			Vector2.new(1150, -2684),
			Vector2.new(1190, -2650),
			Vector2.new(1210, -2590),
			Vector2.new(1160, -2545),
		}, 9),
		walk("BeachWalk", {
			Vector2.new(1160, -2545),
			Vector2.new(1100, -2530),
			Vector2.new(1040, -2540),
			Vector2.new(980, -2528),
			Vector2.new(930, -2545),
			Vector2.new(880, -2590),
			Vector2.new(862, -2660),
		}, 9),
	})
end

local function buildHotel(field: Field, parent: Instance, random: Random)
	const WING_X, WING_AHEAD = 82.5, 15
	const CENTER_FLOORS, WING_FLOORS = 4, 2
	local site = WorldIslandKit.createSite(
		field,
		"CoralPalmHotel",
		HOTEL.X,
		HOTEL.Y,
		180,
		Vector2.new(240, 76)
	)
	box(
		site,
		"Terrace",
		Vector3.new(0, -site.Base / 2, -8),
		Vector3.new(252, site.Base, 84),
		SHELL.Color,
		SHELL.Material
	)
	local function buildBlock(x: number, z: number, size: Vector2, floors: number): Site
		local block = table.clone(site)
		block.Frame = site.Frame * CFrame.new(x, 0, z)
		block.Width, block.Depth = size.X, size.Y
		local built = WorldKit.build(block, {
			Ground = "C",
			Upper = "B",
			Floors = floors,
			Garages = 0,
			Look = {
				Wall = CREAM,
				Ground = Color3.fromRGB(236, 206, 176),
				Trim = WHITE,
				Accent = CLAY,
				IsStucco = true,
			},
			HasBalconies = true,
			Awning = "AwningB",
		})
		WorldHouses.buildTileRoof(
			block,
			Vector3.new(0, built.Top + 1.5, 0),
			size.X + 2,
			size.Y + 2,
			CLAY
		)
		local floor = Vector3.new(size.X - 3, 0.2, size.Y - 3)
		box(block, "RoomFloor", Vector3.yAxis * 0.06, floor, CREAM, Enum.Material.Marble)
		WorldMarina.lightRoom(block, 7.8)
		return block
	end
	local middle = buildBlock(0, 0, Vector2.new(90, 45), CENTER_FLOORS)
	WorldMarina.furnishLounge(middle, middle.Width / 2 - 1.8, middle.Depth / 2 - 1.8)
	for _, side in { -1, 1 } do
		local wing = buildBlock(side * WING_X, -WING_AHEAD, Vector2.new(75, 45), WING_FLOORS)
		WorldMarina.furnishDining(wing, wing.Width / 2 - 1.8, wing.Depth / 2 - 1.8)
		WorldIslandKit.put(site, "PlanterLong", Vector3.new(side * 36, 0, -32), 0)
		WorldPlants.plant(
			"RoyalPalm",
			site.Frame * Vector3.new(side * 33, -0.6, -37),
			1.3,
			random,
			site.Model
		)
	end
	local front = -middle.Depth / 2
	WorldArchitecture.sign(
		site,
		"CORAL PALM RESORT",
		Vector3.new(0, 12.9, front - 26.4),
		Vector2.new(29, 3),
		TEAL,
		WHITE
	)
	for _, x in { -13, 13 } do
		for _, z in { front - 6, front - 24 } do
			box(site, "PortePost", Vector3.new(x, 7, z), Vector3.new(2, 14, 2), CREAM)
		end
	end
	local canopy = Vector3.new(0, 14.6, front - 15)
	box(site, "PorteBeam", canopy - Vector3.yAxis * 0.1, Vector3.new(30, 1.4, 22), WHITE)
	WorldHouses.buildTileRoof(site, canopy + Vector3.yAxis * 0.6, 31, 23, CLAY)
	site.Model:SetAttribute("ReservedFor", "ResortHotel")
	WorldIslandKit.finish(site, "RST-01", "Resort", true, parent)
end

local function buildPoolGarden(field: Field, parent: Instance, random: Random)
	local level = field.GetHeight(POOL.X, POOL.Y) + 0.5
	local site = WorldHarbor.createSite("PoolGarden", CFrame.new(POOL.X, level, POOL.Y))
	local function put(name: string, x: number, z: number, degrees: number, y: number?)
		WorldIslandKit.put(site, name, Vector3.new(x, y or 0.3, z), degrees)
	end
	local deck = Vector3.new(0, -1.4, 0)
	box(site, "PoolTerrace", deck, Vector3.new(104, 3, 62), SHELL.Color, SHELL.Material)
	WorldSuburbs.buildPool(site, Vector3.new(0, 0.3, 0), Vector2.new(64, 26))
	for _, side in { -1, 1 } do
		for index = 0, 5 do
			local x = (index - 2.5) * 13
			put("Lounger", x - 2.4, side * 25, if side < 0 then 180 else 0, 0.1)
			if index % 2 == 0 then
				put("BeachUmbrella", x + 4, side * 26, 0, 0.1)
			end
		end
		for _, x in { -47, 48 } do
			local foot = site.Frame * Vector3.new(x, -0.4, side * 24)
			WorldPlants.plant("CoconutPalm", foot, 1.2, random, site.Model)
		end
	end
	put("TikiBar", -57, 0, -90, 0.1)
	put("Fountain", 57, 0, 0, -0.6)
	WorldArchitecture.patioTable(site, Vector3.new(44, 0.1, 15), CLAY)
	WorldArchitecture.patioTable(site, Vector3.new(44, 0.1, -15), TEAL)
	site.Model.Parent = parent
end

-- Each hut stands on its own deck, off a pier that runs along the shore.
local function buildWaterHuts(parent: Instance): number
	const SPINE_X, DECK_Y = 664, PIER_Y
	const HUT_OUT, DECK = 24, 32
	const ROWS = { -2752, -2706, -2660, -2614, -2568 }
	local function at(x: number, z: number): Vector3
		return Vector3.new(x, DECK_Y, z)
	end
	WorldIslandKit.buildBoardwalk("LagoonPier", {
		Vector3.new(798, PIER_Y, -2660),
		at(760, -2660),
		at(SPINE_X, -2660),
	}, 9, true, parent)
	local spine = {}
	for _, z in ROWS do
		table.insert(spine, at(SPINE_X, z))
	end
	WorldIslandKit.buildBoardwalk("LagoonSpine", spine, 9, false, parent)
	local built = 0
	for _, z in ROWS do
		for _, side in { -1, 1 } do
			-- The pier to the shore takes the middle place on the land side.
			if side == 1 and z == -2660 then
				continue
			end
			built += 1
			local center = at(SPINE_X + side * (HUT_OUT + 2), z)
			local site = WorldHarbor.createSite(
				`LagoonHut{built}`,
				CFrame.new(center) * CFrame.Angles(0, side * math.pi / 2, 0)
			)
			box(
				site,
				"HutDeck",
				Vector3.new(0, -0.6, 1),
				Vector3.new(DECK, 1.2, 42),
				TEAK,
				Enum.Material.WoodPlanks
			)
			for _, x in { -14, 14 } do
				for _, along in { -14, 18 } do
					WorldHarbor.buildPile(site, x, along, -1.2)
				end
			end
			WorldIslandKit.put(site, "ThatchedHut", Vector3.new(0, 0, -1), 0)
			WorldIslandKit.put(site, "Lounger", Vector3.new(-6, 0, 17), 180)
			WorldIslandKit.put(site, "Lounger", Vector3.new(6, 0, 17), 180)
			-- Turned so that the ramp leads off the back of the deck.
			local back = table.clone(site)
			back.Frame *= CFrame.Angles(0, -math.pi / 2, 0)
			WorldHarbor.buildSwimRamp(back, Vector3.new(21.5, 0, 12))
			site.Model:SetAttribute("ReservedFor", "ResortRoom")
			WorldIslandKit.finish(
				site,
				string.format("RST-%02d", built + 1),
				"WaterHut",
				true,
				parent
			)
		end
	end
	return built
end

local function buildCasitas(
	field: Field,
	paths: { Path },
	parent: Instance,
	random: Random,
	first: number
)
	const SIZE = Vector2.new(46, 32)
	const STUCCO_DESIGN = 3
	-- Circles around the hotel, its garden, and the landing.
	local taken = {
		Vector3.new(HOTEL.X, HOTEL.Y, 110),
		Vector3.new(POOL.X, POOL.Y, 84),
		Vector3.new(1040, -2530, 50),
	}
	local built = 0
	for _, order in { 5, 6 } do
		local lots = WorldIslandKit.findLots(field, paths, paths[order], SIZE, 9, 7, taken)
		for _, lot in lots do
			if built >= CASITAS then
				return
			end
			built += 1
			local site = WorldIslandKit.buildHome(
				field,
				paths,
				`Casita{built}`,
				lot,
				SIZE,
				"Middle",
				STUCCO_DESIGN,
				random
			)
			site.Model:SetAttribute("ReservedFor", "ResortRoom")
			local id = string.format("RST-%02d", first + built)
			WorldIslandKit.finish(site, id, "Casita", true, parent)
		end
	end
end

local function buildBeach(field: Field, parent: Instance)
	local site = WorldHarbor.createSite("ResortBeach")
	local function put(name: string, x: number, z: number, degrees: number)
		WorldIslandKit.drop(site, field, name, x, z, degrees)
	end
	put("BeachBar", 938, -2506, 180)
	put("LifeguardTower", 1126, -2476, 180)
	put("VolleyballNet", 1176, -2500, 90)
	put("SurfRack", 1078, -2510, 180)
	put("SurfRack", 1086, -2510, 180)
	for _, x in { 984, 1000, 1016 } do
		put("Kayak", x, -2488, 80)
	end
	for index = 0, 9 do
		local x = 846 + index * 38
		-- Gaps for the bar, the walk, and the lifeguard.
		if math.abs(x - 938) < 34 or math.abs(x - 1040) < 64 or math.abs(x - 1126) < 26 then
			continue
		end
		local shore = WorldIslandKit.findEdge(field, Vector2.new(x, -2560), Vector3.zAxis, 5)
		put("BeachUmbrella", x, shore.Y, 0)
		put("Lounger", x - 5, shore.Y, 180)
		put("Lounger", x + 5, shore.Y, 180)
	end
	put("Gazebo", 838, -2612, -90)
	put("Kiosk", 1062, -2556, 90)
	put("Bench", 1054, -2580, 90)
	put("Bench", 1026, -2580, -90)
	local name = table.clone(site)
	name.Frame = CFrame.new(1066, field.GetHeight(1066, -2504) + 3, -2504)
		* CFrame.Angles(0, math.pi, 0)
	box(name, "NameWall", Vector3.new(0, -1, 0.9), Vector3.new(26, 6.5, 1.4), CREAM)
	WorldArchitecture.sign(name, "CORAL PALM", Vector3.zero, Vector2.new(23, 3.6), TEAL, WHITE)
	site.Model.Parent = parent

	WorldIslandKit.buildLanding({
		Name = "CoralPalmDock",
		Foot = Vector3.new(1040, DOCK_Y, -2469),
		Out = Vector3.zAxis,
		Ramp = 24,
		DeckY = DOCK_Y,
		Length = 150,
		Width = 16,
		Head = 54,
		Front = "To the ferry",
		Back = "Coral Palm Resort",
		Boats = {
			{ At = 112, Side = -1, Prop = "SailingYacht", Beam = 10, Length = 47 },
			{ At = 100, Side = 1, Beam = 22, Length = 70, Class = "Ferry" },
			{ At = 70, Side = -1, Prop = "JetSki", Beam = 4, Length = 9 },
			{ At = 60, Side = -1, Prop = "JetSki", Beam = 4, Length = 9 },
			{ At = 81, Side = -1, Beam = 6, Length = 10, Class = "Small" },
		},
	}, parent, WorldHarbor.getSpawns(parent, "RST"))
end

local function plant(field: Field, paths: { Path }, parent: Instance, random: Random)
	local folder = Instance.new("Folder")
	folder.Name = "Gardens"
	folder.Parent = parent
	for order, path in paths do
		if order > 1 then
			WorldIslandKit.furnishPath(path, 66, folder)
		end
		for index = 3, #path.Road.Points - 2, 7 do
			for _, side in { -1, 1 } do
				local foot = path.Road.Points[index]
					+ path.Road.Sides[index] * side * (path.Spec.Width / 2 + 6.5)
				if
					field.GetHeight(foot.X, foot.Z) > 7 and WorldIslandKit.isOpen(paths, foot, 5)
				then
					WorldPlants.palm(foot - Vector3.yAxis * 1.2, random, folder)
				end
			end
		end
	end
	WorldIslandKit.scatter(field, paths, CENTER, Vector2.new(225, 170), 110, 8.5, 7, function(foot)
		local names = { "PinkShrub", "Bougainvillea", "Fern", "YellowFlowers", "Shrub" }
		WorldIslandKit.clump(foot, names, random, folder)
	end, random)
	WorldIslandKit.scatter(field, paths, CENTER, Vector2.new(250, 195), 90, 5, 14, function(foot)
		WorldPlants.palm(foot, random, folder)
	end, random)
end

function Module.buildAsync(field: Field, paths: { Path }, parent: Instance)
	local random = Random.new(SEED)
	WorldIslandKit.layPaths(paths, parent)
	buildHotel(field, parent, random)
	task.wait()
	buildPoolGarden(field, parent, random)
	local huts = buildWaterHuts(parent)
	task.wait()
	buildCasitas(field, paths, parent, random, huts + 1)
	buildBeach(field, parent)
	task.wait()
	plant(field, paths, parent, random)
	local function mark(name: string, purpose: string, x: number, z: number, size: Vector3)
		WorldIslandKit.markZone(parent, name, purpose, Vector3.new(x, 18, z), size)
	end
	mark("ResortArrival", "IslandArrival", 1040, -2490, Vector3.new(60, 20, 40))
	mark("PoolParty", "SocialEvent", POOL.X, POOL.Y, Vector3.new(110, 20, 70))
	mark("ResortBeachSports", "BeachActivity", 1176, -2500, Vector3.new(50, 20, 40))
end

return Module

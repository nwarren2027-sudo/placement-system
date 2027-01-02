--!strict

--[[
	Heron Key Preserve: marsh and boat channels crossed by plank walks, with a ranger
	station by the landing, a lookout tower, and a camp past the bridge.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldHarbor = require("./WorldHarbor")
const WorldHouses = require("./WorldHouses")
const WorldIslandKit = require("./WorldIslandKit")
const WorldPlants = require("./WorldPlants")
const WorldTerrain = require("./WorldTerrain")

type Field = WorldTerrain.Field
type Path = WorldIslandKit.Path

const SEED = 1304
const CENTER = Vector2.new(900, -200)
const DOCK_Y = 6
const WALK_Y = 10
-- High enough for a small boat to pass beneath.
const BRIDGE_Y = 17
const TOWER = Vector2.new(900, -200)
const CAMP = Vector2.new(885, -448)
const CAMP_Y = 7.5

const DIRT: WorldArchitecture.Surface = {
	Color = Color3.fromRGB(150, 124, 92),
	Material = Enum.Material.Ground,
}
const TIMBER = Color3.fromRGB(112, 86, 62)
const PLANKS = Color3.fromRGB(152, 122, 90)
const GREEN = Color3.fromRGB(44, 74, 52)
const CREAM = Color3.fromRGB(240, 230, 206)

local box = WorldArchitecture.box
local beam = WorldIslandKit.beam

local Module = {}

Module.Name = "MangroveIsland"
Module.Pads = { WorldIslandKit.createPad(CAMP.X, CAMP.Y, Vector2.new(92, 60), CAMP_Y) }

function Module.planPaths(field: Field): { Path }
	return WorldIslandKit.planPaths(field, {
		{
			Name = "LandingPath",
			Points = { Vector2.new(900, 138), Vector2.new(900, 62) },
			Width = 11,
			Surface = DIRT,
			StartY = DOCK_Y,
		},
		{
			Name = "HammockPath",
			Points = {
				Vector2.new(900, 102),
				Vector2.new(850, 106),
				Vector2.new(806, 86),
				Vector2.new(778, 46),
			},
			Width = 8,
			Surface = DIRT,
		},
		{
			Name = "EastPath",
			Points = { Vector2.new(900, 92), Vector2.new(950, 84), Vector2.new(980, 48) },
			Width = 8,
			Surface = DIRT,
		},
	})
end

local function buildStation(field: Field, paths: { Path }, parent: Instance, random: Random)
	local size = Vector2.new(46, 34)
	local site = WorldIslandKit.createSite(field, "RangerStation", 848, 70, 180, size)
	const PORCH = 8
	local look: WorldHouses.Look = {
		Wall = { Color = Color3.fromRGB(128, 104, 76), Material = Enum.Material.WoodPlanks },
		Accent = { Color = CREAM, Material = Enum.Material.WoodPlanks },
		Roof = { Color = GREEN, Material = Enum.Material.Metal },
		Trim = CREAM,
		Door = GREEN,
		HasShutters = false,
		Pitch = 0.5,
	}
	WorldHouses.buildVolumes(site, {
		{
			X = 0,
			Z = PORCH / 2,
			Width = size.X,
			Depth = size.Y - PORCH,
			Floors = 1,
			Roof = "Gable",
			IsRoom = true,
			Doors = { 0 },
		},
	}, look, random)
	local front = -size.Y / 2
	WorldHouses.buildPorch(site, 0, front + PORCH, size.X, PORCH, look, 1)
	local text = Vector3.new(0, 12.8, front - 1)
	WorldArchitecture.sign(
		site,
		"Heron Key Ranger Station",
		text,
		Vector2.new(30, 2.4),
		GREEN,
		CREAM
	)
	WorldArchitecture.frontWalk(WorldIslandKit.reachPath(site, paths, 0), 0, 6, DIRT)
	site.Model:SetAttribute("ReservedFor", "RangerStation")
	WorldIslandKit.finish(site, "MNG-01", "RangerStation", true, parent)
end

-- Stairs wind up inside four posts, one flight to each landing.
local function buildTower(parent: Instance)
	const RISE, FLIGHTS = 12, 5
	const HALF, LANDING = 13, 5
	local wood = Enum.Material.WoodPlanks
	local site = WorldHarbor.createSite("LookoutTower", CFrame.new(TOWER.X, WALK_Y, TOWER.Y))
	local top = RISE * FLIGHTS
	box(
		site,
		"TowerBase",
		Vector3.new(0, -0.55, 0),
		Vector3.new(HALF * 2 + 8, 1, HALF * 2 + 8),
		PLANKS,
		wood
	)
	for _, x in { -HALF, HALF } do
		for _, z in { -HALF, HALF } do
			box(
				site,
				"TowerPost",
				Vector3.new(x, top / 2 - 3, z),
				Vector3.new(1.8, top + 28, 1.8),
				TIMBER,
				Enum.Material.Wood
			)
		end
	end
	local run = HALF - LANDING
	for flight = 1, FLIGHTS do
		-- Alternate flights climb south and north, on alternate sides.
		local side = if flight % 2 == 1 then 1 else -1
		local low, high = (flight - 1) * RISE, flight * RISE
		local x = side * 6
		local from, to = Vector3.new(x, low, side * run), Vector3.new(x, high, -side * run)
		beam(site, "Stairs", from, to, 7, 0.8, PLANKS, wood)
		WorldIslandKit.handrail(
			site,
			from + Vector3.new(side * 3.6, 0, 0),
			to + Vector3.new(side * 3.6, 0, 0),
			TIMBER
		)
		if flight < FLIGHTS then
			box(
				site,
				"StairLanding",
				Vector3.new(0, high - 0.4, -side * (run + LANDING / 2)),
				Vector3.new(HALF * 2, 0.8, LANDING),
				PLANKS,
				wood
			)
			local z = -side * (HALF - 0.3)
			WorldIslandKit.handrail(
				site,
				Vector3.new(-HALF + 1, high, z),
				Vector3.new(HALF - 1, high, z),
				TIMBER
			)
		end
		-- Cross braces on the two sides the stairs run along.
		for _, edge in { -HALF, HALF } do
			beam(
				site,
				"Brace",
				Vector3.new(edge, low, -HALF * side),
				Vector3.new(edge, high, HALF * side),
				0.6,
				0.8,
				TIMBER,
				Enum.Material.Wood
			)
		end
	end
	-- The last flight comes up on the east side, through a gap in the deck.
	local function deck(center: Vector3, size: Vector3)
		box(site, "TowerDeck", center, size, PLANKS, wood)
	end
	deck(Vector3.new(-5.9, top - 0.4, 0), Vector3.new(16.2, 0.8, HALF * 2 + 2))
	deck(Vector3.new(8.1, top - 0.4, -(run + 3)), Vector3.new(11.8, 0.8, 6))
	deck(Vector3.new(8.1, top - 0.4, run + 3), Vector3.new(11.8, 0.8, 6))
	local corner = HALF + 0.6
	local corners = {
		Vector3.new(-corner, top, -corner),
		Vector3.new(corner, top, -corner),
		Vector3.new(corner, top, corner),
		Vector3.new(-corner, top, corner),
	}
	for index, from in corners do
		WorldIslandKit.handrail(site, from, corners[index % #corners + 1], TIMBER)
	end
	WorldIslandKit.handrail(site, Vector3.new(2, top, -run + 1), Vector3.new(2, top, run), TIMBER)
	WorldHouses.buildTileRoof(site, Vector3.new(0, top + 11, 0), 30, 30, GREEN)
	WorldIslandKit.put(site, "WoodBench", Vector3.new(-9, top, 0), -90)
	site.Model:SetAttribute("ReservedFor", "Lookout")
	WorldIslandKit.finish(site, "MNG-02", "ObservationTower", false, parent)
end

local function buildWalks(paths: { Path }, parent: Instance)
	local function at(x: number, z: number, y: number?): Vector3
		return Vector3.new(x, y or WALK_Y, z)
	end
	local function getEnd(order: number): Vector3
		local points = paths[order].Road.Points
		return points[#points] + Vector3.yAxis * 0.1
	end
	local south, west = at(905, 10), at(880, -62)
	local center, eastGate = at(884, -138), at(962, -142)
	local function walk(name: string, points: { Vector3 })
		WorldIslandKit.buildBoardwalk(name, points, 9, true, parent)
	end
	walk("HeronWalk", { getEnd(1), south, west, center, at(894, -184) })
	walk("HammockWalk", {
		getEnd(2),
		at(746, -8),
		at(758, -82),
		at(820, -74),
		west,
	})
	walk("EgretWalk", { getEnd(3), at(990, -8), at(986, -84), eastGate, at(914, -190) })
	walk("PaddleWalk", { center, at(842, -196), at(806, -246, 3), at(786, -266, 2.6) })
	walk("CampBridge", {
		at(903, -216),
		at(908, -258),
		at(911, -304, BRIDGE_Y),
		at(916, -374, BRIDGE_Y),
		at(900, -420, CAMP_Y + 0.4),
	})
end

local function furnish(field: Field, parent: Instance)
	local site = WorldHarbor.createSite("PreserveFurniture")
	local function put(name: string, x: number, z: number, degrees: number)
		WorldIslandKit.drop(site, field, name, x, z, degrees)
	end
	put("PicnicTable", 874, 124, 0)
	put("PicnicTable", 832, 122, 20)
	put("WoodBench", 916, 78, 90)
	put("UtilityBlack", 812, 62, 20)
	put("TrashCan", 916, 86, 90)
	put("SurfRack", 916, 118, 90)
	put("TentB", CAMP.X - 26, CAMP.Y - 6, -120)
	put("TentA", CAMP.X + 4, CAMP.Y - 18, 180)
	put("TentA", CAMP.X + 32, CAMP.Y - 6, 120)
	put("Campfire", CAMP.X + 2, CAMP.Y + 8, 0)
	put("PicnicTable", CAMP.X - 30, CAMP.Y + 16, 30)
	put("StreetBarrel", CAMP.X - 14, CAMP.Y - 20, 0)
	put("CargoCrate", CAMP.X + 20, CAMP.Y - 20, 20)
	-- Boats for rent, afloat at the paddle launch.
	for index, name in { "Canoe", "Kayak", "Canoe", "Kayak" } do
		local spot = Vector3.new(774 - index * 5, 0, -270 + index * 8)
		WorldIslandKit.put(site, name, spot, if name == "Kayak" then 130 else 40)
	end
	for _, spot in { Vector2.new(924, 126), Vector2.new(876, 88) } do
		local board = table.clone(site)
		local y = field.GetHeight(spot.X, spot.Y)
		board.Frame = CFrame.new(spot.X, y, spot.Y) * CFrame.Angles(0, math.pi, 0)
		for _, x in { -4, 4 } do
			local post = Vector3.new(x, 2.6, 0.5)
			box(board, "SignPost", post, Vector3.new(0.7, 7, 0.7), TIMBER, Enum.Material.Wood)
		end
		local text = if spot.X > 900 then "Heron Key Preserve" else "Lookout  |  Camp  |  Paddle"
		local size = Vector2.new(11, 2.6)
		WorldArchitecture.sign(board, text, Vector3.yAxis * 5, size, GREEN, CREAM)
	end
	site.Model.Parent = parent
end

local function plant(field: Field, paths: { Path }, parent: Instance, random: Random)
	local folder = Instance.new("Folder")
	folder.Name = "Wilds"
	folder.Parent = parent
	local function isWet(foot: Vector3): boolean
		return foot.Y < 4.5
	end
	WorldIslandKit.scatter(field, paths, CENTER, Vector2.new(285, 330), 330, -2, 14, function(foot)
		if isWet(foot) then
			local name = if random:NextNumber() < 0.7 then "Mangrove" else "SmallMangrove"
			WorldPlants.plant(name, foot, random:NextNumber(1.3, 2.3), random, folder)
		else
			const DRY = { "Palm", "WildTree", "SmallShadeTree", "WildTree", "DeadTree" }
			local name = DRY[random:NextInteger(1, #DRY)]
			if name == "Palm" then
				WorldPlants.palm(foot, random, folder)
			else
				WorldPlants.plant(name, foot, random:NextNumber(0.7, 1), random, folder)
			end
		end
	end, random)
	WorldIslandKit.scatter(field, paths, CENTER, Vector2.new(285, 330), 170, -1.5, 7, function(foot)
		if isWet(foot) then
			WorldIslandKit.clump(foot, { "Cattail" }, random, folder)
		else
			WorldIslandKit.clump(foot, { "Fern", "Laurel", "Fern" }, random, folder)
		end
	end, random)
end

function Module.buildAsync(field: Field, paths: { Path }, parent: Instance)
	local random = Random.new(SEED)
	WorldIslandKit.layPaths(paths, parent)
	buildStation(field, paths, parent, random)
	buildTower(parent)
	buildWalks(paths, parent)
	furnish(field, parent)
	WorldIslandKit.buildLanding({
		Name = "HeronKeyDock",
		Foot = Vector3.new(900, DOCK_Y, 138),
		Out = Vector3.zAxis,
		Ramp = 26,
		DeckY = DOCK_Y,
		Length = 120,
		Width = 11,
		Front = "To the ferry",
		Back = "Heron Key",
		Boats = {
			{ At = 88, Side = 1, Prop = "Speedboat", Beam = 10, Length = 25 },
			{ At = 88, Side = -1, Beam = 14, Length = 44, Class = "Medium" },
			{ At = 58, Side = 1, Beam = 10, Length = 26 },
		},
	}, parent, WorldHarbor.getSpawns(parent, "MNG"))
	task.wait()
	plant(field, paths, parent, random)
	local function mark(name: string, purpose: string, x: number, z: number, size: Vector3)
		WorldIslandKit.markZone(parent, name, purpose, Vector3.new(x, 14, z), size)
	end
	mark("HeronKeyArrival", "IslandArrival", 900, 128, Vector3.new(40, 20, 30))
	mark("PaddleLaunch", "BoatRental", 786, -262, Vector3.new(40, 20, 40))
	mark("CampHammock", "HiddenDrop", CAMP.X, CAMP.Y, Vector3.new(90, 20, 60))
	mark("MangroveChannel", "SmugglingRoute", 1055, -180, Vector3.new(40, 20, 120))
end

return Module

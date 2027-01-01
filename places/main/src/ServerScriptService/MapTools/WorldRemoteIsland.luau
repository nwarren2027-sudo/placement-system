--!strict

--[[
	Blackwater: an abandoned island. A rotting dock, roofless houses, and a bunker
	lie below a dead radar station, and a freighter rusts on the southeast beach.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldHarbor = require("./WorldHarbor")
const WorldIslandKit = require("./WorldIslandKit")
const WorldPlants = require("./WorldPlants")
const WorldSeaside = require("./WorldSeaside")
const WorldTerrain = require("./WorldTerrain")

type Field = WorldTerrain.Field
type Path = WorldIslandKit.Path

const SEED = 1305
const CENTER = Vector2.new(700, 3110)
const DOCK_Y = 6
const SUMMIT = Vector2.new(645, 3150)
const SUMMIT_Y = 60
const TOWER = Vector2.new(712, 3082)
const TOWER_Y = 52
const BUNKER = Vector2.new(480, 3044)
const BUNKER_Y = 21

const TRACK: WorldArchitecture.Surface = {
	Color = Color3.fromRGB(118, 102, 80),
	Material = Enum.Material.Ground,
}
const RUST = Color3.fromRGB(122, 74, 50)
const ROTTEN = Color3.fromRGB(98, 84, 70)
const CONCRETE = Color3.fromRGB(126, 124, 114)
const BONE = Color3.fromRGB(214, 206, 186)

const RUINS = {
	{ Id = "RMT-01", X = 790, Z = 2892, Degrees = 180 },
	{ Id = "RMT-02", X = 986, Z = 2992, Degrees = 90 },
	{ Id = "RMT-03", X = 548, Z = 2926, Degrees = 0 },
}

local box = WorldArchitecture.box

local Module = {}

Module.Name = "RemoteIsland"
Module.Pads = {
	WorldIslandKit.createPad(SUMMIT.X, SUMMIT.Y, Vector2.new(92, 80), SUMMIT_Y),
	WorldIslandKit.createPad(TOWER.X, TOWER.Y, Vector2.new(34, 34), TOWER_Y),
	WorldIslandKit.createPad(BUNKER.X, BUNKER.Y, Vector2.new(52, 44), BUNKER_Y),
}
for _, ruin in RUINS do
	table.insert(
		Module.Pads,
		WorldIslandKit.createPad(ruin.X, ruin.Z, Vector2.new(62, 46), 10, ruin.Degrees)
	)
end

function Module.planPaths(field: Field): { Path }
	local function track(name: string, points: { Vector2 }, width: number): WorldIslandKit.PathSpec
		return { Name = name, Points = points, Width = width, Surface = TRACK }
	end
	local shore = track("ShoreTrack", {
		Vector2.new(700, 2858),
		Vector2.new(704, 2900),
		Vector2.new(770, 2936),
		Vector2.new(880, 2968),
		Vector2.new(938, 3050),
		Vector2.new(950, 3160),
		Vector2.new(908, 3246),
	}, 10)
	shore.StartY = DOCK_Y
	local west = track("WestTrack", {
		Vector2.new(704, 2894),
		Vector2.new(630, 2886),
		Vector2.new(540, 2888),
		Vector2.new(472, 2930),
		Vector2.new(470, 2985),
		Vector2.new(478, 3020),
	}, 8)
	west.EndY = BUNKER_Y + 0.5
	local hill = track("RadarRoad", {
		Vector2.new(884, 2972),
		Vector2.new(856, 3040),
		Vector2.new(820, 3120),
		Vector2.new(760, 3196),
		Vector2.new(700, 3196),
		Vector2.new(676, 3176),
	}, 10)
	hill.EndY, hill.IsEven = SUMMIT_Y + 0.5, true
	local spur = track("TankPath", {
		Vector2.new(822, 3112),
		Vector2.new(780, 3104),
		Vector2.new(728, 3086),
	}, 8)
	spur.EndY, spur.IsEven = TOWER_Y + 0.5, true
	return WorldIslandKit.planPaths(field, { shore, west, hill, spur })
end

-- Loose boards over the beams that still hold them up.
local function buildBrokenDock(parent: Instance, random: Random)
	const LENGTH, WIDTH, BOARD, RAMP = 128, 10, 2.4, 26
	const LOW_Y = DOCK_Y - 0.3
	local frame = CFrame.fromMatrix(Vector3.new(700, 0, 2858), -Vector3.zAxis, Vector3.yAxis)
	local site = WorldHarbor.createSite("BlackwaterDock", frame)
	local foot = Vector3.new(0, DOCK_Y, 0)
	local low, tip = Vector3.new(RAMP, LOW_Y, 0), Vector3.new(LENGTH, LOW_Y, 0)
	WorldSeaside.clearSlope(frame * foot, frame * low, WIDTH)
	for _, run in { { foot, low }, { low, tip } } do
		for _, z in { -3.6, 0, 3.6 } do
			local offset = Vector3.new(0, -0.45, z)
			local width = if z == 0 then 3 else 1
			WorldIslandKit.beam(
				site,
				"DockBeam",
				run[1] + offset,
				run[2] + offset,
				width,
				1,
				ROTTEN,
				Enum.Material.Wood
			)
		end
		-- Players walk on this, so that nobody drops through a missing board.
		local floor = WorldIslandKit.beam(site, "DockFloor", run[1], run[2], WIDTH, 0.4, ROTTEN)
		floor.Transparency = 1
		floor.CastShadow = false
	end
	for x = 1, LENGTH - 1, BOARD do
		if random:NextNumber() < 0.2 then
			continue
		end
		local y = if x < RAMP then DOCK_Y + (LOW_Y - DOCK_Y) * x / RAMP else LOW_Y
		local plank = box(
			site,
			"DockBoard",
			Vector3.new(x, y - 0.22, random:NextNumber(-0.7, 0.7)),
			Vector3.new(BOARD - 0.25, 0.4, WIDTH - random:NextNumber(0, 2.5)),
			ROTTEN:Lerp(Color3.new(0, 0, 0), random:NextNumber(0, 0.25)),
			Enum.Material.WoodPlanks
		)
		plank.CanCollide = false
		plank.CFrame *= CFrame.Angles(0, math.rad(random:NextNumber(-4, 4)), 0)
	end
	for x = RAMP, LENGTH, 17 do
		for _, side in { -1, 1 } do
			local height = random:NextNumber(0, 5)
			local center = Vector3.new(x, LOW_Y + height / 2 - 14, side * 6.6)
			local pile = WorldArchitecture.cylinder(
				site,
				"OldPiling",
				center,
				28 + height,
				1.6,
				ROTTEN,
				Enum.Material.Wood
			)
			pile.CFrame *= CFrame.Angles(0, math.rad(random:NextNumber(-3, 3)), 0)
		end
	end
	WorldHarbor.buildSwimRamp(site, Vector3.new(LENGTH, LOW_Y, 0))
	local spawns = WorldHarbor.getSpawns(parent, "RMT")
	WorldHarbor.markSpawn(
		frame * CFrame.new(98, 0, 14) * CFrame.Angles(0, -math.pi / 2, 0),
		"Small",
		Vector2.new(10, 26),
		spawns
	)
	WorldHarbor.markSpawn(
		frame * CFrame.new(100, 0, -16) * CFrame.Angles(0, -math.pi / 2, 0),
		"Medium",
		Vector2.new(14, 44),
		spawns
	)
	local warning = table.clone(site)
	warning.Frame = CFrame.new(712, 9.5, 2866)
	for _, x in { -4.4, 4.4 } do
		local post = Vector3.new(x, -2, 0.5)
		box(warning, "SignPost", post, Vector3.new(0.7, 9, 0.7), ROTTEN, Enum.Material.Wood)
	end
	WorldArchitecture.sign(
		warning,
		"BLACKWATER  KEEP OUT",
		Vector3.zero,
		Vector2.new(13, 3),
		RUST,
		BONE
	)
	site.Model.Parent = parent
end

local function buildRuins(field: Field, parent: Instance, random: Random)
	for index, ruin in RUINS do
		local site = WorldHarbor.createSite(
			`Ruin{index}`,
			CFrame.new(ruin.X, field.GetHeight(ruin.X, ruin.Z) - 0.3, ruin.Z)
				* CFrame.Angles(0, math.rad(ruin.Degrees), 0)
		)
		-- Sunk until its foundation is level with the ground that is its floor.
		WorldIslandKit.put(site, "RuinedHouse", Vector3.yAxis * -2.2, 0)
		for _ = 1, 4 do
			local spot = Vector3.new(random:NextNumber(-26, 26), 0, random:NextNumber(24, 32))
			WorldPlants.plant(
				"Fern",
				site.Frame * spot,
				random:NextNumber(0.8, 1.4),
				random,
				site.Model
			)
		end
		site.Model:SetAttribute("ReservedFor", "Ruin")
		WorldIslandKit.finish(site, ruin.Id, "Ruin", true, parent)
	end
end

local function buildBunker(parent: Instance)
	const WIDTH, DEPTH, HEIGHT, WALL = 38, 26, 11, 2
	local site =
		WorldHarbor.createSite("Bunker", CFrame.new(BUNKER.X, BUNKER_Y + 0.4, BUNKER.Y + 2))
	local function slab(name: string, center: Vector3, size: Vector3)
		box(site, name, center, size, CONCRETE, Enum.Material.Concrete)
	end
	local front = -DEPTH / 2 + WALL / 2
	local middle = HEIGHT / 2
	slab("BunkerFloor", Vector3.new(0, -2, -3), Vector3.new(WIDTH, 4, DEPTH + 6))
	slab("BunkerRoof", Vector3.new(0, HEIGHT + 1, 0), Vector3.new(WIDTH + 4, 2, DEPTH + 4))
	slab("BunkerWall", Vector3.new(0, middle, -front), Vector3.new(WIDTH, HEIGHT, WALL))
	for _, side in { -1, 1 } do
		slab(
			"BunkerWall",
			Vector3.new(side * (WIDTH - WALL) / 2, middle, 0),
			Vector3.new(WALL, HEIGHT, DEPTH)
		)
		-- A firing slit on each side of the doorway.
		local x = side * 11.5
		slab("BunkerWall", Vector3.new(x, 2.4, front), Vector3.new(15, 4.8, WALL))
		slab("BunkerWall", Vector3.new(x, 8.9, front), Vector3.new(15, 4.2, WALL))
		slab("BunkerWall", Vector3.new(side * 5.5, middle, front), Vector3.new(3, HEIGHT, WALL))
	end
	slab("BunkerWall", Vector3.new(0, 10, front), Vector3.new(8, 2, WALL))
	WorldIslandKit.put(site, "Metal Shelf", Vector3.new(-12, 0, 9), 0)
	WorldIslandKit.put(site, "CargoCrate", Vector3.new(10, 0, 7), 15)
	WorldIslandKit.put(site, "CargoCrate", Vector3.new(14, 0, 5), -8)
	WorldIslandKit.put(site, "StreetBarrel", Vector3.new(15, 0, 9), 0)
	WorldIslandKit.put(site, "TrashBagA", Vector3.new(-15, 0, -6), 0)
	site.Model:SetAttribute("ReservedFor", "HiddenStash")
	WorldIslandKit.finish(site, "RMT-04", "Bunker", true, parent)
end

local function buildSummit(field: Field, parent: Instance, random: Random)
	local site = WorldHarbor.createSite(
		"RadarStation",
		CFrame.new(SUMMIT.X, field.GetHeight(SUMMIT.X, SUMMIT.Y), SUMMIT.Y)
	)
	WorldIslandKit.put(site, "RadarDish", Vector3.new(-6, 0, 0), 180)
	WorldIslandKit.put(site, "StreetBarrel", Vector3.new(34, 0, 12), 0)
	WorldIslandKit.put(site, "StreetBarrel", Vector3.new(37, 0, 14), 0)
	WorldIslandKit.put(site, "CargoCrateLong", Vector3.new(36, 0, 4), 25)
	site.Model:SetAttribute("ReservedFor", "RadarStation")
	WorldIslandKit.finish(site, "RMT-05", "RadarStation", true, parent)

	local tank = WorldHarbor.createSite(
		"RustedWaterTower",
		CFrame.new(TOWER.X, field.GetHeight(TOWER.X, TOWER.Y) - 0.4, TOWER.Y)
	)
	WorldIslandKit.put(tank, "RustyWaterTower", Vector3.zero, random:NextInteger(0, 90))
	WorldIslandKit.finish(tank, "RMT-06", "WaterTower", false, parent)
end

-- The port's freighter, smaller, rusted, and run up on the beach.
local function buildShipwreck(parent: Instance)
	const SCALE = 0.45
	local site = WorldHarbor.createSite("Shipwreck")
	local ship = WorldIslandKit.put(site, "CargoShip", Vector3.zero, 0)
	for _, part in ship:GetDescendants() do
		if part:IsA("BasePart") then
			part.Color = RUST
			part.Material = Enum.Material.CorrodedMetal
		elseif part:IsA("SurfaceAppearance") then
			part:Destroy()
		end
	end
	ship:ScaleTo(SCALE)
	ship:PivotTo(
		CFrame.lookAlong(Vector3.new(1046, -14, 3304), Vector3.new(-0.9, 0, -0.42))
			* CFrame.Angles(math.rad(5), 0, math.rad(17))
	)
	site.Model:SetAttribute("ReservedFor", "SalvageSite")
	WorldIslandKit.finish(site, "RMT-07", "Shipwreck", true, parent)
end

local function scatterWreckage(field: Field, parent: Instance)
	local site = WorldHarbor.createSite("Wreckage")
	local function put(name: string, x: number, z: number, degrees: number)
		WorldIslandKit.drop(site, field, name, x, z, degrees)
	end
	put("WreckedCar", 742, 2940, 60)
	put("WreckedCar", 914, 3060, 170)
	put("WreckedCar", 700, 3168, 30)
	local boat = Vector3.new(640, field.GetHeight(640, 2866) - 1.2, 2866)
	WorldIslandKit.put(site, "WreckedBoat", boat, 20)
	local second = Vector3.new(990, field.GetHeight(990, 3190) - 1.2, 3190)
	WorldIslandKit.put(site, "WreckedBoat", second, 110)
	put("Campfire", 928, 3214, 0)
	put("CargoCrate", 944, 3244, 30)
	put("CargoCrate", 952, 3236, -10)
	put("CargoCrateLong", 958, 3252, 50)
	put("StreetBarrel", 936, 3256, 0)
	put("Cone", 860, 2984, 0)
	put("RoadBarrier", 874, 2990, 30)
	site.Model.Parent = parent
end

local function plant(field: Field, paths: { Path }, parent: Instance, random: Random)
	local folder = Instance.new("Folder")
	folder.Name = "Wilds"
	folder.Parent = parent
	WorldIslandKit.lineShore(field, CENTER, 420, 30, NumberRange.new(0.5, 1.5), function(spot)
		local nearDock = math.abs(spot.X - 700) < 40 and spot.Y < 2950
		return nearDock or (spot.X > 900 and spot.Y > 3180)
	end, random, folder)
	local radii = Vector2.new(365, 250)
	WorldIslandKit.scatter(field, paths, CENTER, radii, 26, 12, 7, function(foot)
		WorldIslandKit.boulder(foot, random:NextNumber(0.4, 1), random, folder)
	end, random)
	WorldIslandKit.scatter(field, paths, CENTER, radii, 130, 6, 14, function(foot)
		const TREES = { "DeadTree", "DeadTree", "DeadTree", "WildTree" }
		local name = TREES[random:NextInteger(1, #TREES)]
		-- The way to the wreck stays in view.
		if foot.X < 880 or foot.Z < 3170 then
			WorldPlants.plant(name, foot, random:NextNumber(0.75, 1.3), random, folder)
		end
	end, random)
	WorldIslandKit.scatter(field, paths, CENTER, radii, 130, 5, 7, function(foot)
		WorldIslandKit.clump(foot, { "Fern", "Laurel", "Fern" }, random, folder)
	end, random)
end

function Module.buildAsync(field: Field, paths: { Path }, parent: Instance)
	local random = Random.new(SEED)
	WorldIslandKit.layPaths(paths, parent)
	buildBrokenDock(parent, random)
	buildRuins(field, parent, random)
	buildBunker(parent)
	buildSummit(field, parent, random)
	buildShipwreck(parent)
	scatterWreckage(field, parent)
	task.wait()
	plant(field, paths, parent, random)
	local function mark(name: string, purpose: string, at: Vector3, size: Vector3)
		WorldIslandKit.markZone(parent, name, purpose, at, size)
	end
	mark("BlackwaterLanding", "IslandArrival", Vector3.new(700, 15, 2866), Vector3.new(40, 20, 30))
	mark("WreckBeach", "Salvage", Vector3.new(950, 15, 3240), Vector3.new(80, 20, 60))
	mark("RadarSummit", "RareEncounter", Vector3.new(645, 70, 3150), Vector3.new(90, 24, 80))
	mark("BlackwaterBunker", "HiddenStash", Vector3.new(480, 27, 3044), Vector3.new(44, 16, 32))
end

return Module

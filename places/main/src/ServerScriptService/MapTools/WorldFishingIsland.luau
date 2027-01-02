--!strict

--[[
	Gull Harbor: a working quay with three piers, cottages on the lanes behind it, and
	an old lighthouse on the east point.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldHarbor = require("./WorldHarbor")
const WorldHouses = require("./WorldHouses")
const WorldIslandKit = require("./WorldIslandKit")
const WorldPlants = require("./WorldPlants")
const WorldTerrain = require("./WorldTerrain")

type Field = WorldTerrain.Field
type Site = WorldArchitecture.Site
type Path = WorldIslandKit.Path
type Shed = {
	Name: string,
	Id: string,
	Use: string,
	Sign: string,
	X: number,
	Size: Vector2,
	Wall: Color3,
	Roof: Color3,
	Shape: "Gable" | "GableFront" | "Hip",
	Doors: { number },
	HasPorch: boolean?,
}

const SEED = 1303
const CENTER = Vector2.new(40, -90)
const QUAY_Y = 8.5
-- West and east ends, then the landward and seaward edges.
const QUAY_LOW, QUAY_HIGH = Vector2.new(-94, 58), Vector2.new(152, 104)
const SHED_FRONT = 65
const LIGHTHOUSE = Vector2.new(186, -104)
const MAX_COTTAGES = 12

const GRAVEL: WorldArchitecture.Surface = {
	Color = Color3.fromRGB(176, 164, 142),
	Material = Enum.Material.Pebble,
}
const CONCRETE = Color3.fromRGB(162, 158, 148)
const WHITE = Color3.fromRGB(238, 236, 228)
const NAVY = Color3.fromRGB(34, 56, 78)
const PILING = Color3.fromRGB(96, 76, 58)

const SHEDS: { Shed } = {
	{
		Name = "BoatWorks",
		Id = "FSH-01",
		Use = "BoatRepair",
		Sign = "Gull Harbor Boat Works",
		X = -62,
		Size = Vector2.new(48, 38),
		Wall = Color3.fromRGB(106, 128, 138),
		Roof = Color3.fromRGB(92, 88, 84),
		Shape = "GableFront",
		Doors = { -7, 0, 7 },
	},
	{
		Name = "FishHouse",
		Id = "FSH-02",
		Use = "FishMarket",
		Sign = "Tidewater Fish House",
		X = -10,
		Size = Vector2.new(42, 34),
		Wall = Color3.fromRGB(226, 222, 208),
		Roof = Color3.fromRGB(70, 92, 102),
		Shape = "Gable",
		Doors = { -10, 10 },
	},
	{
		Name = "IceHouse",
		Id = "FSH-03",
		Use = "ColdStorage",
		Sign = "Ice",
		X = 30,
		Size = Vector2.new(24, 26),
		Wall = Color3.fromRGB(150, 176, 184),
		Roof = Color3.fromRGB(92, 88, 84),
		Shape = "GableFront",
		Doors = { 0 },
	},
	{
		Name = "BaitShop",
		Id = "FSH-04",
		Use = "FishingShop",
		Sign = "Bait & Tackle",
		X = 84,
		Size = Vector2.new(24, 26),
		Wall = Color3.fromRGB(196, 142, 78),
		Roof = Color3.fromRGB(104, 78, 62),
		Shape = "GableFront",
		Doors = { 0 },
	},
	{
		Name = "Tavern",
		Id = "FSH-05",
		Use = "Restaurant",
		Sign = "The Rusty Anchor",
		X = 124,
		Size = Vector2.new(42, 32),
		Wall = Color3.fromRGB(146, 62, 52),
		Roof = Color3.fromRGB(78, 74, 72),
		Shape = "Hip",
		Doors = { 0 },
		HasPorch = true,
	},
}

local box = WorldArchitecture.box
local cylinder = WorldArchitecture.cylinder

local Module = {}

Module.Name = "FishingIsland"
Module.Pads = { WorldIslandKit.createPad(29, 40, Vector2.new(238, 52), QUAY_Y - 0.6) }

function Module.planPaths(field: Field): { Path }
	local function lane(name: string, points: { Vector2 }, width: number): WorldIslandKit.PathSpec
		return { Name = name, Points = points, Width = width, Surface = GRAVEL }
	end
	local harbor = lane("HarborLane", {
		Vector2.new(60, 70),
		Vector2.new(58, 20),
		Vector2.new(42, -40),
		Vector2.new(30, -95),
	}, 12)
	harbor.StartY = QUAY_Y - 0.1
	return WorldIslandKit.planPaths(field, {
		harbor,
		lane("NetmakersLane", {
			Vector2.new(56, 4),
			Vector2.new(0, -6),
			Vector2.new(-62, -42),
			Vector2.new(-92, -110),
			Vector2.new(-62, -188),
			Vector2.new(4, -214),
			Vector2.new(44, -165),
			Vector2.new(30, -95),
		}, 9),
		lane("LighthouseLane", {
			Vector2.new(32, -88),
			Vector2.new(84, -78),
			Vector2.new(130, -96),
			Vector2.new(168, -104),
		}, 9),
		lane("GullLane", {
			Vector2.new(58, 14),
			Vector2.new(112, 6),
			Vector2.new(160, -20),
			Vector2.new(172, -62),
			Vector2.new(162, -102),
		}, 9),
		lane("NorthLane", {
			Vector2.new(42, -165),
			Vector2.new(84, -186),
			Vector2.new(132, -170),
			Vector2.new(150, -130),
			Vector2.new(146, -100),
		}, 9),
	})
end

local function buildQuay(parent: Instance, random: Random)
	const THICKNESS = 26
	local site = WorldHarbor.createSite("HarborQuay")
	local middle, size = (QUAY_LOW + QUAY_HIGH) / 2, QUAY_HIGH - QUAY_LOW
	-- The lane's level ground runs on past its end, over the quay and the berths.
	const AHEAD, HEADROOM, DEPTH = 26, 18, 12
	local terrain = workspace.Terrain
	terrain:FillBlock(
		CFrame.new(middle.X, HEADROOM / 2, middle.Y + AHEAD / 2),
		Vector3.new(size.X, HEADROOM, size.Y + AHEAD),
		Enum.Material.Air
	)
	terrain:FillBlock(
		CFrame.new(middle.X, -DEPTH / 2, QUAY_HIGH.Y + AHEAD / 2),
		Vector3.new(size.X, DEPTH, AHEAD),
		Enum.Material.Water
	)
	box(
		site,
		"Quay",
		Vector3.new(middle.X, QUAY_Y - THICKNESS / 2, middle.Y),
		Vector3.new(size.X, THICKNESS, size.Y),
		CONCRETE,
		Enum.Material.Concrete
	)
	box(
		site,
		"QuayEdge",
		Vector3.new(middle.X, QUAY_Y - 1.4, QUAY_HIGH.Y),
		Vector3.new(size.X + 1, 2.8, 1.4),
		PILING,
		Enum.Material.Wood
	)
	for x = QUAY_LOW.X + 8, QUAY_HIGH.X, 16 do
		WorldHarbor.buildPile(site, x, QUAY_HIGH.Y + 1.2, QUAY_Y - 0.4)
	end
	local function put(name: string, x: number, z: number, degrees: number)
		WorldIslandKit.put(site, name, Vector3.new(x, QUAY_Y, z), degrees)
	end
	for _, x in { -80, -26, 18, 96, 146 } do
		local foot = Vector3.new(x, QUAY_Y + 0.9, QUAY_HIGH.Y - 3)
		cylinder(site, "Bollard", foot, 1.8, 1.6, NAVY, Enum.Material.Metal)
		put("StreetLight", x + 4, QUAY_HIGH.Y - 2, 0)
	end
	put("FishCrates", -14, 96, 90)
	put("FishCrates", 102, 97, 90)
	for index, x in { -36, -32, 28, 32 } do
		put("NetRack", x, 94 + index % 2 * 2, 0)
	end
	for _, spot in { Vector2.new(-2, 74), Vector2.new(6, 75), Vector2.new(22, 90) } do
		put("Pallet", spot.X, spot.Y, random:NextInteger(-15, 15))
		put("CargoCrate", spot.X, spot.Y - 0.5, random:NextInteger(-15, 15))
	end
	for _, spot in { Vector2.new(-38, 72), Vector2.new(-35, 74), Vector2.new(98, 70) } do
		put("StreetBarrel", spot.X, spot.Y, 0)
	end
	put("BoatTrailer", -82, 82, 90)
	put("PickupWhite", 20, 80, 78)
	put("Bench", 72, 100, 180)
	put("Bench", 48, 100, 180)
	for _, x in { 112, 124, 136 } do
		put("PicnicTable", x, 82, 0)
	end
	site.Model.Parent = parent
end

local function buildSheds(field: Field, parent: Instance, random: Random)
	const PORCH = 7
	for _, shed in SHEDS do
		local size = shed.Size
		local z = SHED_FRONT - size.Y / 2
		local site = WorldIslandKit.createSite(field, shed.Name, shed.X, z, 180, size)
		-- Every shop's floor is level with the quay.
		local lift = QUAY_Y + 0.05 - site.Frame.Y
		site.Frame += Vector3.yAxis * lift
		site.Base += math.max(lift, 0) + 2
		local look: WorldHouses.Look = {
			Wall = { Color = shed.Wall, Material = Enum.Material.WoodPlanks },
			Accent = { Color = WHITE, Material = Enum.Material.WoodPlanks },
			Roof = { Color = shed.Roof, Material = Enum.Material.CorrodedMetal },
			Trim = WHITE,
			Door = NAVY,
			HasShutters = false,
			Pitch = 0.55,
		}
		local inset = if shed.HasPorch then PORCH else 0
		WorldHouses.buildVolumes(site, {
			{
				X = 0,
				Z = inset / 2,
				Width = size.X,
				Depth = size.Y - inset,
				Floors = 1,
				Roof = shed.Shape,
				IsRoom = true,
				Doors = shed.Doors,
			},
		}, look, random)
		local front = -size.Y / 2
		if shed.HasPorch then
			WorldHouses.buildPorch(site, 0, front + PORCH, size.X, PORCH, look, 0.8)
		end
		WorldArchitecture.sign(
			site,
			shed.Sign,
			Vector3.new(0, if shed.HasPorch then 12.6 else 10.2, front - 1.9),
			Vector2.new(math.min(size.X - 6, #shed.Sign * 1.5 + 4), 2.2),
			NAVY,
			WHITE
		)
		site.Model:SetAttribute("ReservedFor", shed.Use)
		WorldIslandKit.finish(site, shed.Id, shed.Use, true, parent)
	end
end

local function buildPiers(parent: Instance)
	local spawns = WorldHarbor.getSpawns(parent, "FSH")
	local function pier(name: string, x: number, length: number, boats: { WorldIslandKit.Boat })
		WorldIslandKit.buildLanding({
			Name = name,
			Foot = Vector3.new(x, QUAY_Y, QUAY_HIGH.Y),
			Out = Vector3.zAxis,
			Ramp = 18,
			Length = length,
			Width = if name == "GullHarborDock" then 14 else 9,
			Front = if name == "GullHarborDock" then "To the ferry" else nil,
			Back = if name == "GullHarborDock" then "Gull Harbor" else nil,
			Boats = boats,
		}, parent, spawns)
	end
	pier("WestPier", -56, 108, {
		{ At = 50, Side = 1, Prop = "Trawler", Beam = 19, Length = 37 },
		{ At = 88, Side = -1, Prop = "Trawler", Beam = 19, Length = 37 },
		{ At = 44, Side = -1, Beam = 19, Length = 38, Class = "Medium" },
	})
	pier("GullHarborDock", 60, 130, {
		{ At = 92, Side = 1, Beam = 20, Length = 60, Class = "Large" },
		{ At = 40, Side = 1, Prop = "Speedboat", Beam = 10, Length = 25 },
		{ At = 106, Side = -1, Beam = 10, Length = 26, Class = "Small" },
	})
	pier("EastPier", 130, 96, {
		{ At = 50, Side = 1, Prop = "Trawler", Beam = 19, Length = 37 },
		{ At = 42, Side = -1, Beam = 10, Length = 26, Class = "Small" },
		{ At = 76, Side = -1, Prop = "Speedboat", Beam = 10, Length = 25 },
	})
end

local function buildLighthouse(
	field: Field,
	paths: { Path },
	parent: Instance,
	random: Random,
	taken: WorldIslandKit.Taken
)
	local x, z = LIGHTHOUSE.X, LIGHTHOUSE.Y
	local site = WorldIslandKit.createSite(field, "GullPointLight", x, z, 90, Vector2.new(30, 30))
	cylinder(site, "LightBase", Vector3.new(0, -2.4, 0), 5, 34, CONCRETE, Enum.Material.Cobblestone)
	WorldIslandKit.put(site, "Lighthouse", Vector3.new(0, 0, 0), 0)
	site.Model:SetAttribute("ReservedFor", "Lookout")
	WorldIslandKit.finish(site, "FSH-06", "Lighthouse", true, parent)
	table.insert(taken, Vector3.new(x, z, 22))

	local lot = { Center = Vector2.new(140, -68), Degrees = 0 }
	local home = WorldIslandKit.buildHome(
		field,
		paths,
		"KeepersCottage",
		lot,
		Vector2.new(32, 28),
		"Affordable",
		1,
		random
	)
	home.Model:SetAttribute("ReservedFor", "PlayerHousing")
	WorldIslandKit.finish(home, "FSH-07", "Cottage", true, parent)
	table.insert(taken, Vector3.new(140, -68, 24))
end

local function buildCottages(
	field: Field,
	paths: { Path },
	parent: Instance,
	random: Random,
	taken: WorldIslandKit.Taken
)
	const SIZE = Vector2.new(32, 28)
	local built = 0
	for _, order in { 1, 2, 4, 5 } do
		for _, lot in WorldIslandKit.findLots(field, paths, paths[order], SIZE, 8, 5.5, taken) do
			if built >= MAX_COTTAGES then
				return
			end
			built += 1
			local site = WorldIslandKit.buildHome(
				field,
				paths,
				`Cottage{built}`,
				lot,
				SIZE,
				"Affordable",
				built % 2,
				random
			)
			local yard = site.Frame * Vector3.new(6, 0, SIZE.Y / 2 + 6)
			local ground = field.GetHeight(yard.X, yard.Z) - site.Frame.Y
			if math.abs(ground) < 5 then
				local line = if built % 2 == 0 then "WashingLineA" else "WashingLineB"
				WorldIslandKit.put(site, line, Vector3.new(6, ground, SIZE.Y / 2 + 6), 0)
			end
			site.Model:SetAttribute("ReservedFor", "PlayerHousing")
			local id = string.format("FSH-%02d", built + 7)
			WorldIslandKit.finish(site, id, "Cottage", true, parent)
		end
		task.wait()
	end
end

local function plant(field: Field, paths: { Path }, parent: Instance, random: Random)
	local folder = Instance.new("Folder")
	folder.Name = "Greenery"
	folder.Parent = parent
	WorldIslandKit.lineShore(field, CENTER, 240, 24, NumberRange.new(0.35, 0.95), function(spot)
		return spot.Y > 20
	end, random, folder)
	for order, path in paths do
		if order < 5 then
			WorldIslandKit.furnishPath(path, 72, folder)
		end
	end
	local radii = Vector2.new(205, 165)
	WorldIslandKit.scatter(field, paths, CENTER, radii, 60, 5, 14, function(foot)
		local names = { "StreetTree", "WildTree", "SmallShadeTree", "ShadeTree", "CoconutPalm" }
		local name = names[random:NextInteger(1, #names)]
		WorldPlants.plant(name, foot, random:NextNumber(0.7, 1), random, folder)
	end, random)
	WorldIslandKit.scatter(field, paths, CENTER, radii, 90, 4, 7, function(foot)
		WorldIslandKit.clump(foot, { "Shrub", "Laurel", "Fern", "YellowFlowers" }, random, folder)
	end, random)
end

function Module.buildAsync(field: Field, paths: { Path }, parent: Instance)
	local random = Random.new(SEED)
	WorldIslandKit.layPaths(paths, parent)
	buildQuay(parent, random)
	buildSheds(field, parent, random)
	buildPiers(parent)
	task.wait()
	local taken: WorldIslandKit.Taken = {}
	for x = -80, 140, 20 do
		table.insert(taken, Vector3.new(x, 44, 20))
	end
	buildLighthouse(field, paths, parent, random, taken)
	buildCottages(field, paths, parent, random, taken)
	plant(field, paths, parent, random)
	local function mark(name: string, purpose: string, x: number, z: number, size: Vector3)
		WorldIslandKit.markZone(parent, name, purpose, Vector3.new(x, 18, z), size)
	end
	mark("HarborQuay", "FishingJobs", 30, 86, Vector3.new(230, 20, 34))
	mark("GullHarborArrival", "IslandArrival", 60, 116, Vector3.new(30, 20, 30))
	mark("FishBuyer", "SellCatch", -10, 74, Vector3.new(30, 20, 14))
end

return Module

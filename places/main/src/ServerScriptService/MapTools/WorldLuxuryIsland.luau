--!strict

--[[
	Orchid Key, the luxury island: a hilltop estate above a ring drive, with a
	waterfront home and private dock on every side but the landing's.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldHarbor = require("./WorldHarbor")
const WorldHouses = require("./WorldHouses")
const WorldIslandKit = require("./WorldIslandKit")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldSuburbs = require("./WorldSuburbs")
const WorldTerrain = require("./WorldTerrain")

type Field = WorldTerrain.Field
type Path = WorldIslandKit.Path

const SEED = 1301
const CENTER = Vector2.new(99, -3645)
const RING = Vector2.new(200, 120)
const HILLTOP_Y = 32
const DOCK_Y = 5.5
const COURT_Y = HILLTOP_Y + 0.5
const HOME_SIZE = Vector2.new(84, 46)
const HOME_SETBACK = 12
-- Degrees around the ring, from the east toward the south.
const HOMES = { 5, 47, 133, 175, 214, 252, 288, 326 }

const PAVERS: WorldArchitecture.Surface = {
	Color = Color3.fromRGB(198, 184, 160),
	Material = Enum.Material.Cobblestone,
}
const STONE: WorldArchitecture.Surface = {
	Color = Color3.fromRGB(222, 214, 198),
	Material = Enum.Material.Limestone,
}
const WHITE = Color3.fromRGB(242, 240, 234)
const NAVY = Color3.fromRGB(26, 54, 88)
const GOLD = Color3.fromRGB(214, 180, 104)

local box = WorldArchitecture.box

local function getRingPoint(degrees: number): Vector2
	local angle = math.rad(degrees)
	return CENTER + Vector2.new(math.cos(angle) * RING.X, math.sin(angle) * RING.Y)
end

local function createRing(): { Vector2 }
	local points = {}
	for degrees = 0, 340, 20 do
		table.insert(points, getRingPoint(degrees))
	end
	return points
end

local Module = {}

Module.Name = "LuxuryIsland"
Module.Pads = { WorldIslandKit.createPad(99, -3665, Vector2.new(190, 100), HILLTOP_Y) }

function Module.planPaths(field: Field): { Path }
	return WorldIslandKit.planPaths(field, {
		{
			Name = "RingDrive",
			Points = createRing(),
			Width = 18,
			Surface = PAVERS,
			IsClosed = true,
		},
		{
			Name = "ArrivalDrive",
			Points = { getRingPoint(90), Vector2.new(99, -3382) },
			Width = 18,
			Surface = PAVERS,
			EndY = DOCK_Y,
		},
		{
			Name = "HillDrive",
			Points = {
				getRingPoint(165),
				Vector2.new(-61, -3588),
				Vector2.new(-1, -3578),
				Vector2.new(45, -3600),
				Vector2.new(57, -3632),
			},
			Width = 16,
			Surface = PAVERS,
			EndY = COURT_Y,
			IsEven = true,
		},
		{
			Name = "GardenSteps",
			Points = { Vector2.new(99, -3534), Vector2.new(99, -3616) },
			Width = 14,
			Surface = STONE,
			EndY = COURT_Y,
			IsEven = true,
			IsSteps = true,
		},
	})
end

local function buildEstate(field: Field, parent: Instance, random: Random)
	local lot = { Center = Vector2.new(99, -3685), Degrees = 180 }
	local size = Vector2.new(110, 54)
	const ESTATE_DESIGN = 2
	local site = WorldIslandKit.createSite(
		field,
		"OrchidKeyEstate",
		lot.Center.X,
		lot.Center.Y,
		lot.Degrees,
		size
	)
	WorldHouses.build(site, "Luxury", ESTATE_DESIGN, random)
	-- The site faces south, so its front is toward the steps and its left is east.
	local front = -size.Y / 2
	box(
		site,
		"MotorCourt",
		Vector3.new(0, -1.5, front - 21),
		Vector3.new(104, 3, 42),
		PAVERS.Color,
		PAVERS.Material
	)
	WorldIslandKit.put(site, "Fountain", Vector3.new(0, 0, front - 22), 0)
	for _, side in { -1, 1 } do
		WorldIslandKit.put(site, "PlanterRound", Vector3.new(side * 19, 0, front - 35), 0)
		WorldIslandKit.put(site, "StreetLight", Vector3.new(side * 47, 0, front - 38), 180)
		for step = 0, 2 do
			local foot = Vector3.new(side * (22 + step * 9), -0.3, front - 44)
			WorldPlants.plant("Hedge", site.Frame * foot, 1.5, random, site.Model)
		end
	end
	WorldProps.car(site.Frame * CFrame.new(36, 0, front - 12), random, site.Model)
	WorldSuburbs.buildPool(site, Vector3.new(-76, 0.1, 4), Vector2.new(24, 44))
	for _, z in { -14, 2, 18 } do
		WorldIslandKit.put(site, "Lounger", Vector3.new(-91.5, 0.4, z), -90)
	end
	WorldIslandKit.put(site, "UmbrellaTable", Vector3.new(-60, 0.4, 29), 0)
	local pad = Vector3.new(76, -1, 2)
	WorldArchitecture.cylinder(
		site,
		"Helipad",
		pad,
		3,
		34,
		Color3.fromRGB(96, 98, 102),
		Enum.Material.Concrete
	)
	for _, x in { -4, 4 } do
		box(site, "HelipadMark", pad + Vector3.new(x, 1.52, 0), Vector3.new(1.6, 0.1, 14), WHITE)
	end
	box(site, "HelipadMark", pad + Vector3.yAxis * 1.52, Vector3.new(8, 0.1, 1.6), WHITE)
	site.Model:SetAttribute("ReservedFor", "LuxuryEstate")
	WorldIslandKit.finish(site, "LUX-01", "Mansion", true, parent)
end

local function buildHomes(field: Field, paths: { Path }, parent: Instance, random: Random)
	for index, degrees in HOMES do
		local angle = math.rad(degrees)
		local out = Vector2.new(math.cos(angle) / RING.X, math.sin(angle) / RING.Y).Unit
		local outward = Vector3.new(out.X, 0, out.Y)
		local center = getRingPoint(degrees) + out * (9 + HOME_SETBACK + HOME_SIZE.Y / 2)
		local lot = { Center = center, Degrees = WorldIslandKit.getDegrees(-outward) }
		local site, house = WorldIslandKit.buildHome(
			field,
			paths,
			`OrchidKeyHome{index}`,
			lot,
			HOME_SIZE,
			"Luxury",
			index,
			random
		)
		local drive = WorldIslandKit.reachPath(site, paths, house.GarageX)
		WorldArchitecture.driveway(drive, house.GarageX, 18, PAVERS)
		if index % 2 == 0 then
			local spot = CFrame.new(house.GarageX, 0.1, -HOME_SIZE.Y / 2 - 9)
			WorldProps.car(site.Frame * spot, random, site.Model)
		end
		local pool = Vector3.new(18, 0.1, HOME_SIZE.Y / 2 + 12)
		box(
			site,
			"PoolBase",
			pool - Vector3.yAxis * 7.5,
			Vector3.new(41, 12, 22),
			STONE.Color,
			STONE.Material
		)
		WorldSuburbs.buildPool(site, pool, Vector2.new(30, 12))
		for _, side in { -1, 1 } do
			local foot = site.Frame * Vector3.new(side * (HOME_SIZE.X / 2 + 7), -0.6, 10)
			local ground = field.GetHeight(foot.X, foot.Z) - 0.3
			local rooted = Vector3.new(foot.X, ground, foot.Z)
			WorldPlants.palm(rooted, random, site.Model)
			WorldIslandKit.clump(rooted, { "Bougainvillea", "PinkShrub" }, random, site.Model)
		end
		-- Beside the pool, where the way around the house stays open.
		local shore = center + out * (HOME_SIZE.Y / 2 + 4)
		local right = site.Frame.RightVector * -18
		local yard = shore + Vector2.new(right.X, right.Z)
		local edge = WorldIslandKit.findEdge(field, yard, outward, 4)
		WorldIslandKit.laySteppingStones(field, yard, edge, site.Model)
		WorldIslandKit.buildHomeDock(field, edge, outward, parent)
		site.Model:SetAttribute("ReservedFor", "PlayerHousing")
		WorldIslandKit.finish(site, string.format("LUX-%02d", index + 1), "Villa", true, parent)
		task.wait()
	end
end

local function buildArrival(field: Field, parent: Instance)
	WorldIslandKit.buildLanding({
		Name = "OrchidKeyDock",
		Foot = Vector3.new(99, DOCK_Y, -3383),
		Out = Vector3.zAxis,
		Ramp = 14,
		DeckY = DOCK_Y,
		Length = 150,
		Width = 14,
		Head = 50,
		Front = "To the ferry",
		Back = "Orchid Key",
		Boats = {
			{ At = 105, Side = -1, Prop = "LuxuryYacht", Beam = 20, Length = 72 },
			{ At = 112, Side = 1, Beam = 20, Length = 60, Class = "Large" },
			{ At = 60, Side = 1, Beam = 10, Length = 26, Class = "Small" },
		},
	}, parent, WorldHarbor.getSpawns(parent))

	local site = WorldHarbor.createSite("Arrival")
	local function put(name: string, x: number, z: number, degrees: number)
		local spot = Vector3.new(x, field.GetHeight(x, z), z)
		WorldIslandKit.put(site, name, spot, degrees)
	end
	put("Kiosk", 115, -3440, 90)
	for index = 0, 2 do
		put("GolfCart", 123 + index * 9, -3456, 180)
	end
	put("Gazebo", 45, -3458, 180)
	put("Bench", 83, -3440, -90)
	put("Bench", 83, -3470, -90)
	local board = WorldHarbor.createSite(
		"Name",
		CFrame.new(125, field.GetHeight(125, -3502) + 2.6, -3502) * CFrame.Angles(0, math.pi, 0)
	)
	board.Model:Destroy()
	board.Model = site.Model
	box(
		board,
		"NameWall",
		Vector3.new(0, -0.6, 0.9),
		Vector3.new(28, 6, 1.4),
		STONE.Color,
		STONE.Material
	)
	WorldArchitecture.sign(board, "ORCHID KEY", Vector3.zero, Vector2.new(25, 3.6), NAVY, GOLD)
	site.Model.Parent = parent
end

local function plant(field: Field, paths: { Path }, parent: Instance, random: Random)
	local folder = Instance.new("Folder")
	folder.Name = "Gardens"
	folder.Parent = parent
	WorldIslandKit.lineShore(field, CENTER, 340, 22, NumberRange.new(0.35, 0.7), function(spot)
		return math.abs(spot.X - CENTER.X) < 75 and spot.Y > CENTER.Y + 95
	end, random, folder)
	-- Palms in step along both drives, which the rest of the planting keeps clear of.
	for order = 1, 2 do
		local road = paths[order].Road
		for index = 4, #road.Points - 2, 9 do
			for _, side in { -1, 1 } do
				local foot = road.Points[index] + road.Sides[index] * side * 13
				if WorldIslandKit.isOpen(paths, foot, 5) then
					WorldPlants.plant("RoyalPalm", foot - Vector3.yAxis, 1.15, random, folder)
				end
			end
		end
	end
	WorldIslandKit.furnishPath(paths[1], 78, folder)
	WorldIslandKit.furnishPath(paths[3], 60, folder)
	for z = -3540, -3610, -9 do
		for _, side in { -1, 1 } do
			local x = CENTER.X + side * 11
			local foot = Vector3.new(x, field.GetHeight(x, z) - 0.4, z)
			WorldPlants.plant(
				if z % 2 == 0 then "Hedge" else "PinkShrub",
				foot,
				1.1,
				random,
				folder
			)
		end
	end
	local radii = Vector2.new(190, 112)
	WorldIslandKit.scatter(field, paths, CENTER, radii, 70, 9, 7, function(foot)
		local names = { "Bougainvillea", "PinkShrub", "Laurel", "YellowFlowers", "Fern" }
		WorldIslandKit.clump(foot, names, random, folder)
	end, random)
	WorldIslandKit.scatter(field, paths, CENTER, radii, 34, 9, 14, function(foot)
		local names = { "ShadeTree", "SmallShadeTree", "CoconutPalm", "StreetTree" }
		WorldPlants.plant(names[random:NextInteger(1, 4)], foot, 1, random, folder)
	end, random)
	WorldIslandKit.scatter(field, paths, CENTER, Vector2.new(325, 245), 60, 6, 14, function(foot)
		if random:NextNumber() < 0.5 then
			WorldPlants.palm(foot, random, folder)
		else
			WorldIslandKit.clump(foot, { "Shrub", "Bougainvillea", "Fern" }, random, folder)
		end
	end, random)
end

function Module.buildAsync(field: Field, paths: { Path }, parent: Instance)
	local random = Random.new(SEED)
	-- Made first, so that the homes' docks number their berths from it too.
	WorldHarbor.getSpawns(parent, "LUX")
	WorldIslandKit.layPaths(paths, parent)
	buildEstate(field, parent, random)
	buildHomes(field, paths, parent, random)
	buildArrival(field, parent)
	task.wait()
	plant(field, paths, parent, random)
	local size = Vector3.new(60, 20, 40)
	local function mark(name: string, purpose: string, x: number, y: number, z: number)
		WorldIslandKit.markZone(parent, name, purpose, Vector3.new(x, y + 10, z), size)
	end
	mark("OrchidKeyArrival", "IslandArrival", 99, 6, -3440)
	mark("EstateCourt", "HighValueHeist", 99, HILLTOP_Y, -3635)
	mark("EstateHelipad", "HelicopterAccess", 23, HILLTOP_Y, -3683)
end

return Module

--!strict

--[[
	Solmare Beach's shores: the promenade, boardwalk, beach, and pleasure pier on the
	ocean side, the marina and small docks on the bay side, the ferry dock at the
	north end, and the park at the south tip.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldHarbor = require("./WorldHarbor")
const WorldMarina = require("./WorldMarina")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")
const WorldSites = require("./WorldSites")
const WorldSuburbs = require("./WorldSuburbs")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site
type Field = WorldTerrain.Field
type Circle = { Center: Vector2, Radius: number }
-- Distances from the middle of the boulevard toward the sea.
type Shore = {
	Road: WorldRoads.Road,
	GetSpot: (z: number, reach: number) -> CFrame,
	GetWaterline: (z: number) -> number,
}

const SEED = 1111
const PROMENADE_FROM, PROMENADE_WIDTH = 38, 24
const PROMENADE_TO = PROMENADE_FROM + PROMENADE_WIDTH
const BOARDWALK, BOARDWALK_WIDTH = 105, 16
const BOARDWALK_TO = BOARDWALK + BOARDWALK_WIDTH / 2
const BOARDWALK_RISE = 0.3
const NORTH_END, SOUTH_END = -1900, 1860
const BOARDWALK_NORTH, BOARDWALK_SOUTH = -1850, 1800
const PIER_Z, PIER_WIDTH, PIER_TIP = 600, 24, 2865

-- Where paths cross the dunes to the sand, most of them at the ends of streets.
const ACCESSES =
	{ -1840, -1580, -1350, -1010, -700, -450, -250, -60, 115, 290, 450, 770, 945, 1235, 1480, 1650 }
const TOWERS = { -1700, -1200, -760, -340, 200, 860, 1330, 1740 }

const BAY_X = 1478
const BASIN = { Low = Vector2.new(1228, 40), High = Vector2.new(BAY_X, 480) }

const PINK = Color3.fromRGB(240, 186, 190)
const CREAM = Color3.fromRGB(248, 238, 218)
const BRICK = Color3.fromRGB(206, 158, 140)
const STONE = Color3.fromRGB(196, 190, 178)
const TEAK = Color3.fromRGB(176, 138, 100)
const WHITE = Color3.fromRGB(244, 242, 236)
const NAVY = Color3.fromRGB(26, 54, 88)
const TEAL = Color3.fromRGB(44, 158, 152)
const CORAL = Color3.fromRGB(236, 112, 96)
const TOWEL_COLORS = {
	CORAL,
	TEAL,
	Color3.fromRGB(252, 206, 92),
	Color3.fromRGB(88, 150, 220),
	Color3.fromRGB(232, 130, 176),
}
-- The lifeguard towers are repainted in pairs, the walls and then the trim.
const TOWER_PAINTS = {
	{ Color3.fromRGB(72, 206, 204), Color3.fromRGB(252, 214, 92) },
	{ Color3.fromRGB(246, 150, 176), Color3.fromRGB(120, 214, 220) },
	{ Color3.fromRGB(252, 206, 100), Color3.fromRGB(240, 122, 100) },
	{ Color3.fromRGB(160, 216, 160), Color3.fromRGB(250, 168, 188) },
}

local box = WorldArchitecture.box
local cylinder = WorldArchitecture.cylinder
local sign = WorldArchitecture.sign
local put = WorldHarbor.put
local layDeck = WorldHarbor.layDeck

local Module = {}

local function rect(x: number, z: number, width: number, depth: number): WorldSuburbs.Rect
	return {
		Center = Vector2.new(x, z),
		Right = Vector2.xAxis,
		HalfWidth = width / 2,
		HalfDepth = depth / 2,
	}
end

--[[
	Ground that this module builds on, for the island's lots to keep off.
]]
Module.Reserved = {
	rect(1500, 260, 150, 500),
	rect(1950, -2370, 70, 170),
	rect(1520, -620, 240, 22),
	rect(1540, 1860, 210, 22),
	rect(1950, 2400, 520, 220),
}

local function isNear(z: number, spots: { number }, reach: number): boolean
	for _, spot in spots do
		if math.abs(z - spot) < reach then
			return true
		end
	end
	return false
end

local function isAccess(z: number, reach: number): boolean
	return isNear(z, ACCESSES, reach) or math.abs(z - PIER_Z) < reach + PIER_WIDTH / 2 - 5
end

local function findShore(field: Field, network: WorldRoads.Network): Shore
	local boulevard: WorldRoads.Road? = nil
	for _, road in network.Roads do
		if road.Name == "OceanBoulevard" then
			boulevard = road
		end
	end
	if not boulevard then
		error("Solmare Beach has no Ocean Boulevard")
	end
	-- Faces the sea, level with the road, this far out from its middle.
	local function getSpot(z: number, reach: number): CFrame
		local best, nearest = 1, math.huge
		for index, point in boulevard.Points do
			local distance = math.abs(point.Z - z)
			if distance < nearest and point.X > 2100 then
				best, nearest = index, distance
			end
		end
		local out = -boulevard.Sides[best]
		local point = boulevard.Points[best]
		local at = point + out * reach
		return CFrame.lookAlong(at + Vector3.zAxis * (z - point.Z), out)
	end
	return {
		Road = boulevard,
		GetSpot = getSpot,
		GetWaterline = function(z)
			for reach = BOARDWALK_TO, 480, 4 do
				local spot = getSpot(z, reach).Position
				if field.GetHeight(spot.X, spot.Z) < 2.5 then
					return reach
				end
			end
			return 480
		end,
	}
end

local function layShoreStrips(shore: Shore, parent: Instance)
	local site = WorldHarbor.createSite("Promenade")
	local function lay(
		name: string,
		reach: number,
		width: number,
		thickness: number,
		rise: number,
		color: Color3,
		material: Enum.Material,
		options: {
			Shift: ((index: number) -> number)?,
			HasGaps: boolean?,
			IsBoardwalk: boolean?,
		}?
	)
		local north, south = NORTH_END, SOUTH_END
		if options and options.IsBoardwalk then
			north, south = BOARDWALK_NORTH, BOARDWALK_SOUTH
		end
		WorldRoads.layStrip(shore.Road, {
			Name = name,
			Lateral = -reach,
			Width = width,
			Thickness = thickness,
			Rise = rise,
			Color = color,
			Material = material,
			Shift = options and options.Shift,
			Keep = function(_, point)
				local isAlong = point.X > 2100 and point.Z > north and point.Z < south
				local hasGap = options and options.HasGaps and isAccess(point.Z, 9)
				return isAlong and not hasGap
			end,
		}, site.Model)
	end
	const BRICKS, SMOOTH = Enum.Material.Brick, Enum.Material.Concrete
	local middle = PROMENADE_FROM + PROMENADE_WIDTH / 2
	lay("PromenadePaving", middle, PROMENADE_WIDTH, 3, 0.62, PINK, BRICKS)
	lay("PromenadeBorder", PROMENADE_FROM + 1.4, 2.4, 3, 0.67, CREAM, BRICKS)
	lay("PromenadeBorder", PROMENADE_TO - 1.4, 2.4, 3, 0.67, CREAM, BRICKS)
	lay("PromenadeWave", middle, 4.4, 3, 0.67, CREAM, BRICKS, {
		Shift = function(index)
			return math.sin(index * math.pi / 5) * 5
		end,
	})
	lay("SeatWall", PROMENADE_TO + 0.8, 1.8, 5, 3, CREAM, SMOOTH, { HasGaps = true })
	lay("SeatWallCap", PROMENADE_TO + 0.8, 2.6, 0.5, 3.4, WHITE, SMOOTH, { HasGaps = true })
	lay(
		"Boardwalk",
		BOARDWALK,
		BOARDWALK_WIDTH,
		1.6,
		BOARDWALK_RISE,
		TEAK,
		Enum.Material.WoodPlanks,
		{ IsBoardwalk = true }
	)
	site.Model.Parent = parent
end

local function dressPromenade(shore: Shore, parent: Instance, random: Random)
	local site = WorldHarbor.createSite("PromenadeFurniture")
	local model = site.Model
	local slot = 0
	for z = NORTH_END + 14, SOUTH_END - 14, 14 do
		slot += 1
		if isAccess(z, 11) then
			continue
		end
		local edge = shore.GetSpot(z, PROMENADE_TO - 3) + Vector3.yAxis * 0.62
		local kind = slot % 6
		if kind == 0 or kind == 3 then
			WorldPlants.palm(edge.Position, random, model)
		elseif kind == 1 then
			-- Benches face the sea over the low wall.
			WorldProps.place("Bench", edge * CFrame.new(0, 0, 1), model)
		elseif kind == 4 then
			WorldProps.place("StreetLight", edge * CFrame.Angles(0, math.pi, 0), model)
		elseif slot % 12 == 2 then
			WorldProps.place("PlanterRound", edge * CFrame.new(0, 0, 1), model)
		elseif slot % 12 == 5 then
			WorldProps.place("BicycleCoral", edge * CFrame.new(0, 0, 1), model)
		elseif slot % 12 == 8 then
			WorldProps.place("TrashCan", edge, model)
		end
	end
	-- Vendors stand to one side of the paths to the sand.
	for index, z in ACCESSES do
		local vendor = shore.GetSpot(z + 19, PROMENADE_TO - 7) + Vector3.yAxis * 0.68
		local name = if index % 3 == 0
			then "CandyCart"
			elseif index % 3 == 1 then "HotdogStand"
			else "Kiosk"
		WorldProps.place(name, vendor * CFrame.Angles(0, math.pi, 0), model)
	end
	model.Parent = parent
end

local function buildAccesses(field: Field, shore: Shore, parent: Instance)
	local site = WorldHarbor.createSite("BeachAccess")
	for index, z in ACCESSES do
		local gate = shore.GetSpot(z, PROMENADE_TO - 0.4).Position + Vector3.yAxis * 0.6
		local walk = shore.GetSpot(z, BOARDWALK_TO - BOARDWALK_WIDTH + 0.6).Position
			+ Vector3.yAxis * (BOARDWALK_RISE + 0.04)
		if z < BOARDWALK_NORTH or z > BOARDWALK_SOUTH then
			continue
		end
		layDeck(site, gate, walk, 12)
		const RAMP = 16
		local top = shore.GetSpot(z, BOARDWALK_TO - 0.4).Position
			+ Vector3.yAxis * (BOARDWALK_RISE + 0.02)
		local foot = shore.GetSpot(z, BOARDWALK_TO + RAMP).Position
		foot = Vector3.new(foot.X, field.GetHeight(foot.X, foot.Z) + 0.1, foot.Z)
		layDeck(site, top, foot, 12)
		local post = shore.GetSpot(z, PROMENADE_TO + 4)
		local board = WorldHarbor.createSite("AccessSign", post * CFrame.Angles(0, math.pi, 0))
		board.Model = site.Model
		for _, side in { -1, 1 } do
			box(
				board,
				"GatePost",
				Vector3.new(side * 6.6, 5.5, 0),
				Vector3.new(0.8, 12, 0.8),
				WHITE
			)
		end
		local text = `Beach Access {index}`
		const CENTER, SIZE = Vector3.new(0, 10.6, 0), Vector2.new(13.6, 2.2)
		sign(board, text, CENTER, SIZE, TEAL, WHITE)
		sign(board, text, CENTER + Vector3.zAxis * 0.5, SIZE, TEAL, WHITE, true)
	end
	site.Model.Parent = parent
end

local function plantDunes(field: Field, shore: Shore, parent: Instance, random: Random)
	local site = WorldHarbor.createSite("Dunes")
	const PLANTS = { "Shrub", "Hedge", "Shrub", "PinkShrub" }
	for z = NORTH_END + 10, SOUTH_END - 10, 13 do
		for _, reach in { 71, 82, 91 } do
			local spot = shore.GetSpot(z + random:NextNumber(-5, 5), reach).Position
			if isAccess(spot.Z, 13) or random:NextNumber() < 0.25 then
				continue
			end
			local foot = Vector3.new(spot.X, field.GetHeight(spot.X, spot.Z), spot.Z)
			if random:NextNumber() < 0.24 then
				WorldPlants.palm(foot, random, site.Model)
			else
				local name = PLANTS[random:NextInteger(1, #PLANTS)]
				WorldPlants.plant(name, foot, random:NextNumber(0.6, 1), random, site.Model)
			end
		end
	end
	site.Model.Parent = parent
end

local function paintTower(tower: Model, index: number)
	const WALLS = { ["04afec"] = 1, ["039acc"] = 2 } :: { [string]: number? }
	local paint = TOWER_PAINTS[(index - 1) % #TOWER_PAINTS + 1]
	for _, part in tower:GetDescendants() do
		local choice = if part:IsA("BasePart") then WALLS[part.Color:ToHex()] else nil
		if choice and part:IsA("BasePart") then
			part.Color = paint[choice]
		end
	end
end

local function dressBeach(field: Field, shore: Shore, parent: Instance, random: Random)
	local site = WorldHarbor.createSite("BeachLife")
	local model = site.Model
	local taken: { Circle } = {}
	-- On the sand here, facing the sea, or nil when something else is this close.
	local function claim(z: number, reach: number, radius: number): CFrame?
		local spot = shore.GetSpot(z, reach)
		local flat = Vector2.new(spot.X, spot.Z)
		for _, circle in taken do
			if (circle.Center - flat).Magnitude < circle.Radius + radius then
				return nil
			end
		end
		table.insert(taken, { Center = flat, Radius = radius })
		return spot + Vector3.yAxis * (field.GetHeight(flat.X, flat.Y) - spot.Y)
	end
	for _, z in ACCESSES do
		claim(z, BOARDWALK_TO + 10, 15)
	end
	claim(PIER_Z, 140, 30)
	claim(PIER_Z, 190, 30)
	claim(PIER_Z, 240, 30)
	for index, z in TOWERS do
		local reach = math.max(shore.GetWaterline(z) - 44, BOARDWALK_TO + 26)
		local spot = claim(z, reach, 24)
		if spot then
			paintTower(WorldProps.place("LifeguardTower", spot, model), index)
		end
	end
	for index, z in { -1450, -900, -160, 370, 690, 1100, 1560 } do
		local spot = claim(z, BOARDWALK_TO + 26, 24)
		if spot and index % 2 == 0 then
			WorldProps.place("VolleyballNet", spot * CFrame.Angles(0, math.pi / 2, 0), model)
		elseif spot then
			WorldProps.place("TikiBar", spot, model)
			for _, side in { -1, 1 } do
				WorldProps.place("UmbrellaTable", spot * CFrame.new(side * 15, 0, -2), model)
			end
		end
	end
	for index, z in { -1300, -960, -510, -110, 160, 500, 890, 1190, 1430 } do
		local spot = claim(z, BOARDWALK_TO + 7, 8)
		if spot then
			local name = if index % 3 == 2 then "LifeguardChair" else "SurfRack"
			WorldProps.place(name, spot, model)
		end
	end
	for z = NORTH_END + 30, SOUTH_END - 30, 20 do
		-- Busiest in front of the Neon Mile, and quiet toward both ends.
		local crowd = math.clamp(0.46 - math.abs(z - 80) / 4200, 0.1, 0.46)
		for reach = BOARDWALK_TO + 14, shore.GetWaterline(z) - 14, 24 do
			if random:NextNumber() > crowd then
				continue
			end
			local spot = claim(z + random:NextNumber(-4, 4), reach + random:NextNumber(-4, 4), 9)
			if not spot then
				continue
			end
			WorldProps.place("BeachUmbrella", spot, model)
			for _, side in { -1, 1 } do
				if random:NextNumber() < 0.5 then
					WorldProps.place("Lounger", spot * CFrame.new(side * 4, 0, -1), model)
				else
					local towel = WorldRoads.createBox(
						"Towel",
						Vector3.new(3.2, 0.16, 7),
						spot * CFrame.new(side * 4, 0.12, -2),
						TOWEL_COLORS[random:NextInteger(1, #TOWEL_COLORS)]
					)
					towel.CanCollide = false
					towel.CastShadow = false
					towel.Parent = model
				end
			end
		end
	end
	model.Parent = parent
end

local function buildPleasurePier(shore: Shore, parent: Instance)
	const Y = 11.8
	const PLATFORM = Vector2.new(130, 110)
	local site = WorldHarbor.createSite("SolmarePier")
	local start = shore.GetSpot(PIER_Z, PROMENADE_TO - 1).X
	local sand = shore.GetSpot(PIER_Z, BOARDWALK_TO + 12).X
	layDeck(site, Vector3.new(start, Y, PIER_Z), Vector3.new(PIER_TIP, Y, PIER_Z), PIER_WIDTH)
	local middle = Vector3.new(PIER_TIP + PLATFORM.X / 2, Y - 0.04, PIER_Z)
	layDeck(
		site,
		middle - Vector3.xAxis * PLATFORM.X / 2,
		middle + Vector3.xAxis * PLATFORM.X / 2,
		PLATFORM.Y
	)
	for x = sand + 14, PIER_TIP - 10, 36 do
		for _, side in { -1, 1 } do
			WorldHarbor.buildPile(site, x, PIER_Z + side * (PIER_WIDTH / 2 - 2), Y - 1.5)
		end
	end
	for x = PIER_TIP + 5, PIER_TIP + PLATFORM.X, 40 do
		for offset = -PLATFORM.Y / 2 + 5, PLATFORM.Y / 2, 33 do
			WorldHarbor.buildPile(site, x, PIER_Z + offset, Y - 1.5)
		end
	end

	const RAIL = 23
	for x = sand + RAIL / 2, PIER_TIP - RAIL / 2, RAIL do
		for _, side in { -1, 1 } do
			put(site, "Railing", Vector3.new(x, Y, PIER_Z + side * (PIER_WIDTH / 2 - 0.7)), 0)
		end
	end
	for x = PIER_TIP + RAIL / 2 + 1, PIER_TIP + PLATFORM.X - 8, RAIL do
		for _, side in { -1, 1 } do
			put(site, "Railing", Vector3.new(x, Y, PIER_Z + side * (PLATFORM.Y / 2 - 0.7)), 0)
		end
	end
	for _, offset in { -42, -19, 19, 42 } do
		put(site, "Railing", Vector3.new(PIER_TIP + PLATFORM.X - 0.7, Y, PIER_Z + offset), 90)
		if math.abs(offset) > 20 then
			put(site, "Railing", Vector3.new(PIER_TIP + 0.7, Y, PIER_Z + offset), 90)
		end
	end
	-- The gap left in the middle of the far railing leads down into the water.
	local ramp = WorldHarbor.createSite("SwimRamp")
	ramp.Model = site.Model
	WorldHarbor.buildSwimRamp(ramp, Vector3.new(PIER_TIP + PLATFORM.X, Y, PIER_Z))

	local index = 0
	for x = sand + 24, PIER_TIP - 14, 30 do
		index += 1
		local side = if index % 2 == 0 then 1 else -1
		local edge = PIER_Z + side * (PIER_WIDTH / 2 - 3)
		put(site, "StreetLight", Vector3.new(x, Y, edge), if side == 1 then 0 else 180)
		local seat = PIER_Z - side * (PIER_WIDTH / 2 - 3)
		put(site, "Bench", Vector3.new(x, Y, seat), if side == 1 then 0 else 180)
		if index % 4 == 2 then
			put(site, "TrashCan", Vector3.new(x + 6, Y, seat), 0)
		end
	end

	put(site, "FerrisWheel", Vector3.new(PIER_TIP + 96, Y, PIER_Z - 14), 90)
	put(site, "Carousel", Vector3.new(PIER_TIP + 32, Y, PIER_Z + 33), 0)
	put(site, "FoodTruck", Vector3.new(PIER_TIP + 20, Y, PIER_Z - 43), 90)
	put(site, "FoodTruck", Vector3.new(PIER_TIP + 44, Y, PIER_Z - 43), 90)
	put(site, "CandyCart", Vector3.new(PIER_TIP + 62, Y, PIER_Z + 42), 0)
	put(site, "Kiosk", Vector3.new(PIER_TIP + 84, Y, PIER_Z + 44), 0)
	for _, x in { 18, 34, 50 } do
		put(site, "UmbrellaTable", Vector3.new(PIER_TIP + x, Y, PIER_Z - 24), 0)
	end
	for _, spot in { Vector2.new(8, -20), Vector2.new(8, 18), Vector2.new(62, 26) } do
		put(site, "StreetLight", Vector3.new(PIER_TIP + spot.X, Y, PIER_Z + spot.Y), 0)
	end

	-- The arch where the pier leaves the promenade.
	local gate = WorldHarbor.createSite(
		"Gate",
		CFrame.lookAlong(Vector3.new(start + 4, Y, PIER_Z), -Vector3.xAxis)
	)
	gate.Model = site.Model
	for _, side in { -1, 1 } do
		cylinder(gate, "GateTower", Vector3.new(side * 14, 9, 0), 22, 5, PINK)
		cylinder(gate, "GateRing", Vector3.new(side * 14, 13, 0), 1, 6.4, WHITE)
		cylinder(gate, "GateCap", Vector3.new(side * 14, 20.6, 0), 1.2, 7, CORAL)
	end
	box(gate, "GateBeam", Vector3.new(0, 17, 0), Vector3.new(24, 6, 2), WHITE)
	const BOARD = Vector2.new(23, 4.4)
	sign(gate, "Solmare Pier", Vector3.new(0, 17, -1.2), BOARD, CORAL, CREAM)
	sign(gate, "Solmare Beach", Vector3.new(0, 17, 1.2), BOARD, CORAL, CREAM, true)
	WorldSites.finish(site, "BCH-L2", "PleasurePier", false, parent)
end

--[[
	Digs away the sand standing above a deck's slope, which the shore's own rounder
	slope would otherwise bury.
]]
function Module.clearSlope(from: Vector3, to: Vector3, width: number)
	const HEADROOM, BELOW = 12, 0.8
	local middle = CFrame.lookAt(from:Lerp(to, 0.5), to)
	workspace.Terrain:FillBlock(
		middle * CFrame.new(0, (HEADROOM - BELOW) / 2, 0),
		Vector3.new(width + 3, HEADROOM + BELOW, (to - from).Magnitude + 2),
		Enum.Material.Air
	)
end

-- Deepens the bay in front of the marina, and squares off the land behind it.
local function dredgeBasin(field: Field)
	const CELL, BLEND, FLOOR, LAND_TOP = 4, 60, -16, 10
	const LAND_TO = 1548
	local terrain = workspace.Terrain
	local low, high = BASIN.Low, BASIN.High
	for z = low.Y - BLEND, high.Y + BLEND, CELL do
		-- Outside the basin the banks climb back to the natural shore.
		local outside = math.max(low.Y - z, z - high.Y, 0) / BLEND
		local share = 1 - outside * outside * (3 - 2 * outside)
		for x = low.X, LAND_TO, CELL do
			local natural = field.GetHeight(x + CELL / 2, z + CELL / 2)
			local target = if x < high.X
				then math.min(natural, FLOOR)
				else math.max(natural, LAND_TOP)
			local height = natural + (target - natural) * share
			if math.abs(height - natural) < 0.4 then
				continue
			end
			local function fill(from: number, to: number, material: Enum.Material)
				if to > from then
					terrain:FillBlock(
						CFrame.new(x + CELL / 2, (from + to) / 2, z + CELL / 2),
						Vector3.new(CELL, to - from, CELL),
						material
					)
				end
			end
			if height < natural then
				-- Water doesn't displace sand, so the sand goes first.
				fill(height, math.max(natural + 4, 0), Enum.Material.Air)
				fill(height, 0, Enum.Material.Water)
			else
				fill(math.min(natural - 6, -20), height, Enum.Material.Grass)
			end
		end
	end
end

local function buildBayMarina(
	field: Field,
	network: WorldRoads.Network,
	parent: Instance,
	spawns: Instance,
	random: Random
)
	const Y, WIDTH = WorldHarbor.PromenadeY, 26
	const NORTH, SOUTH = 24, 496
	dredgeBasin(field)
	local site = WorldHarbor.createSite("BaysidePromenade")
	local length, middle = SOUTH - NORTH, (NORTH + SOUTH) / 2
	local function lay(name: string, x: number, width: number, rise: number, color: Color3)
		box(
			site,
			name,
			Vector3.new(x, Y + rise - 1.5, middle),
			Vector3.new(width, 3, length),
			color,
			Enum.Material.Brick
		)
	end
	lay("PromenadePaving", BAY_X + WIDTH / 2, WIDTH, 0, BRICK)
	lay("PromenadeBorder", BAY_X + 1.5, 3, 0.05, CREAM)
	lay("PromenadeBorder", BAY_X + WIDTH - 1.5, 3, 0.05, CREAM)
	box(
		site,
		"Seawall",
		Vector3.new(BAY_X - 1.4, Y - 13, middle),
		Vector3.new(3, 26.1, length),
		STONE,
		Enum.Material.Concrete
	)
	const PIERS: { WorldHarbor.Pier } = {
		{
			Name = "PierA",
			Z = 140,
			From = 0,
			To = 176,
			Width = 8,
			North = {
				Length = 25,
				Width = 13,
				Class = "Small",
				Boats = { "Speedboat", "", "JetSki", "Speedboat", "" },
			},
			South = {
				Length = 25,
				Width = 13,
				Class = "Small",
				Boats = { "", "Speedboat", "Speedboat", "", "JetSki" },
			},
		},
		{
			Name = "PierB",
			Z = 0,
			From = 0,
			To = 194,
			Width = 10,
			North = {
				Length = 42,
				Width = 17,
				Class = "Medium",
				Boats = { "SailingYacht", "", "MotorYacht", "SailingYacht", "" },
			},
			South = {
				Length = 42,
				Width = 17,
				Class = "Medium",
				Boats = { "", "MotorYacht", "SailingYacht", "", "SailingYacht" },
			},
		},
		{
			Name = "PierC",
			Z = -140,
			From = 0,
			To = 194,
			Width = 10,
			North = {
				Length = 42,
				Width = 24,
				Class = "Medium",
				Boats = { "MotorYacht", "", "Trawler", "SailingYacht" },
			},
			South = {
				Length = 25,
				Width = 13,
				Class = "Small",
				Boats = { "Speedboat", "", "Speedboat", "" },
			},
		},
	}
	-- Turned around, so that its piers lead west into the bay.
	local frame = CFrame.new(BAY_X, 0, middle) * CFrame.Angles(0, math.pi, 0)
	for _, pier in PIERS do
		WorldHarbor.buildPier(pier, parent, spawns, frame)
	end
	const LANDINGS = { 120, 260, 400 }
	local slot = 0
	for z = NORTH + 12, SOUTH - 12, 23 do
		slot += 1
		if not isNear(z, LANDINGS, 18) then
			put(site, "Railing", Vector3.new(BAY_X + 0.6, Y, z), 90)
		end
		if not isNear(z, LANDINGS, 10) then
			local lamp = Vector3.new(BAY_X + 4, Y, z + 4)
			put(site, if slot % 2 == 0 then "StreetLight" else "Bench", lamp, 90)
		end
		-- Clear of the ways to the two halls.
		if not isNear(z, { 190, 330 }, 12) then
			local foot = Vector3.new(BAY_X + WIDTH - 4, Y, z)
			WorldPlants.palm(foot, random, site.Model)
		end
	end
	put(site, "Kiosk", Vector3.new(BAY_X + 15, Y, 58), 90)
	put(site, "HotdogStand", Vector3.new(BAY_X + 15, Y, 462), 90)

	const HALLS = {
		{ Name = "Solmare Beach Marina Club", Z = 190, Use = "MarinaClub", Accent = NAVY },
		{ Name = "Dockside Grill", Z = 330, Use = "Restaurant", Accent = CORAL },
	}
	for index, hall in HALLS do
		const X, HALL_WIDTH, HALL_DEPTH = 1540, 60, 30
		local lot = WorldSites.createSite(
			field,
			network,
			Vector2.new(X, hall.Z),
			Vector3.new(HALL_WIDTH, 15, HALL_DEPTH),
			Vector3.xAxis,
			hall.Name,
			60
		)
		WorldArchitecture.grounds(lot, random)
		WorldMarina.buildHall(lot, {
			Name = hall.Name,
			Height = 15,
			Wall = WHITE,
			Accent = hall.Accent,
			Floor = Enum.Material.WoodPlanks,
			Terrace = 20,
		})
		local x, z = HALL_WIDTH / 2 - 1.2, HALL_DEPTH / 2 - 1.2
		if index == 1 then
			WorldMarina.furnishLounge(lot, x, z)
		else
			WorldMarina.furnishDining(lot, x, z)
		end
		WorldMarina.lightRoom(lot, 8.8)
		lot.Model:SetAttribute("ReservedFor", if index == 1 then "BoatDealership" else "Restaurant")
		WorldSites.finish(lot, `BCH-H{index}`, hall.Use, true, parent)
	end
	-- Ways in from Bayside Road at both ends and between the halls.
	for _, z in { 60, 260, 460 } do
		for x = 1510, 1640, 2 do
			local edge, _, roadPoint = WorldRoads.getRoad(network, Vector2.new(x, z))
			if roadPoint and edge < 0 then
				local curb = Vector3.new(x + 1, roadPoint.Y + 0.56, z)
				local walk = WorldHarbor.createSite("MarinaWay")
				walk.Model = site.Model
				layDeck(walk, Vector3.new(BAY_X + WIDTH - 1, Y - 0.06, z), curb, 12)
				break
			end
		end
	end
	site.Model.Parent = parent
end

-- One small pier on the bay, with a boardwalk to it from Bayside Road.
local function buildBayDock(
	network: WorldRoads.Network,
	name: string,
	x: number,
	z: number,
	shallow: number,
	parent: Instance,
	spawns: Instance
)
	local frame = CFrame.new(x, 0, z) * CFrame.Angles(0, math.pi, 0)
	local site = WorldHarbor.buildPier({
		Name = name,
		Z = 0,
		From = 0,
		To = 36 + shallow + 13 * 8,
		Width = 8,
		Shallow = shallow,
		North = {
			Length = 25,
			Width = 13,
			Class = "Small",
			Boats = { "Speedboat", "", "JetSki", "" },
		},
		South = {
			Length = 25,
			Width = 13,
			Class = "Small",
			Boats = { "", "Speedboat", "", "Speedboat" },
		},
	}, parent, spawns, frame)
	const Y = WorldHarbor.PromenadeY
	for reach = x + 20, x + 320, 2 do
		local edge, _, roadPoint = WorldRoads.getRoad(network, Vector2.new(reach, z))
		if roadPoint and edge < 0 then
			local curb = Vector3.new(x - reach - 1, roadPoint.Y + 0.56, 0)
			layDeck(site, curb, Vector3.new(0, Y, 0), 10)
			for lamp = x + 14, reach - 10, 36 do
				put(site, "StreetLight", Vector3.new(x - lamp, Y + 0.2, 4.4), 0)
			end
			return
		end
	end
	error(`{name} has no road near it`)
end

local function buildFerryLanding(
	network: WorldRoads.Network,
	parent: Instance,
	spawns: Instance,
	random: Random
)
	const X, SHORE_Z, DOCK_X, DOCK_Z = 1950, -2436, -224, 1100
	-- Moves the marina's ferry dock here, turned to run north.
	local frame = CFrame.new(X, 0, SHORE_Z)
		* CFrame.Angles(0, math.pi / 2, 0)
		* CFrame.new(-DOCK_X, 0, -DOCK_Z)
	WorldHarbor.buildFerryDock(
		"BeachFerryDock",
		"Solmare Beach Ferry",
		"Welcome to Solmare Beach",
		parent,
		spawns,
		frame
	)
	const RAMP, DECK_Y, DOCK_WIDTH, DOCK_LENGTH = 28, 5, 40, 139
	local shore = Vector3.new(X, WorldHarbor.PromenadeY, SHORE_Z)
	local low = Vector3.new(X, DECK_Y, SHORE_Z - RAMP)
	Module.clearSlope(shore, low, DOCK_WIDTH)
	Module.clearSlope(low, low - Vector3.zAxis * (DOCK_LENGTH - RAMP), DOCK_WIDTH)
	local site = WorldHarbor.createSite("FerryWalk")
	const Y, WIDTH = WorldHarbor.PromenadeY, 20
	for z = SHORE_Z, -2200, 2 do
		local edge, _, roadPoint = WorldRoads.getRoad(network, Vector2.new(X, z))
		if roadPoint and edge < 0 then
			layDeck(
				site,
				Vector3.new(X, Y, SHORE_Z),
				Vector3.new(X, roadPoint.Y + 0.56, z + 1),
				WIDTH
			)
			for spot = SHORE_Z + 14, z - 34, 24 do
				for _, side in { -1, 1 } do
					local foot = Vector3.new(X + side * (WIDTH / 2 + 5), 9.6, spot)
					WorldPlants.plant("RoyalPalm", foot, 1.15, random, site.Model)
					local seat = Vector3.new(X + side * (WIDTH / 2 - 2), Y + 0.3, spot + 12)
					put(site, if side == 1 then "Bench" else "StreetLight", seat, side * 90)
				end
			end
			break
		end
	end
	site.Model.Parent = parent
end

local function buildSouthPark(
	field: Field,
	network: WorldRoads.Network,
	parent: Instance,
	random: Random
)
	const CENTER, REACH, Y = Vector3.new(1950, 10.7, 2368), Vector2.new(150, 46), 10.7
	local site = WorldHarbor.createSite("SouthwindPark")
	const CELL, LAWN = 8, Vector2.new(200, 84)
	for x = -LAWN.X, LAWN.X, CELL do
		for z = -LAWN.Y, LAWN.Y, CELL do
			if Vector2.new(x / LAWN.X, z / LAWN.Y).Magnitude < 1 then
				local corner = Vector3.new(CENTER.X - 6 + x, 0, CENTER.Z + z)
				local region = Region3.new(corner, corner + Vector3.new(CELL, 16, CELL))
				workspace.Terrain:ReplaceMaterial(
					region:ExpandToGrid(4),
					4,
					Enum.Material.Sand,
					Enum.Material.Grass
				)
			end
		end
	end
	local corners = {}
	for index = 0, 16 do
		local angle = index * math.pi / 8
		table.insert(
			corners,
			Vector2.new(CENTER.X + math.cos(angle) * REACH.X, CENTER.Z + math.sin(angle) * REACH.Y)
		)
	end
	local loop = WorldHarbor.createWalk(corners, Y)
	WorldRoads.layStrip(loop, {
		Name = "ParkPath",
		Lateral = 0,
		Width = 10,
		Thickness = 4,
		Rise = 0,
		Color = PINK,
		Material = Enum.Material.Brick,
	}, site.Model)
	local function layPath(from: Vector3, to: Vector3)
		local path = box(
			site,
			"ParkPath",
			Vector3.zero,
			Vector3.new(10, 4, (to - from).Magnitude),
			PINK,
			Enum.Material.Brick
		)
		path.CFrame = CFrame.lookAt(from:Lerp(to, 0.5), to) * CFrame.new(0, -2.04, 0)
	end
	layPath(CENTER - Vector3.xAxis * REACH.X, CENTER + Vector3.xAxis * REACH.X)
	for z = CENTER.Z, 2200, -2 do
		local edge, _, roadPoint = WorldRoads.getRoad(network, Vector2.new(CENTER.X, z))
		if roadPoint and edge < 0 then
			layPath(CENTER, Vector3.new(CENTER.X, roadPoint.Y + 0.6, z - 1))
			local gate = WorldHarbor.createSite(
				"Gate",
				CFrame.lookAlong(Vector3.new(CENTER.X, Y, z + 6), -Vector3.zAxis)
			)
			gate.Model = site.Model
			for _, side in { -1, 1 } do
				box(
					gate,
					"GatePost",
					Vector3.new(side * 10, 5, 0),
					Vector3.new(2.4, 14, 2.4),
					WHITE
				)
			end
			sign(gate, "Southwind Park", Vector3.new(0, 11, 0), Vector2.new(22, 3.4), TEAL, CREAM)
			break
		end
	end
	local lookout = CENTER + Vector3.zAxis * REACH.Y
	cylinder(site, "Plaza", CENTER - Vector3.yAxis * 1.9, 4, 48, CREAM, Enum.Material.Brick)
	put(site, "Fountain", CENTER + Vector3.yAxis * 0.1, 0)
	put(site, "Gazebo", lookout + Vector3.new(0, 0, 20), 0)
	for index = 0, 7 do
		local angle = (index + 0.5) * math.pi / 4
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		WorldProps.place("Bench", CFrame.lookAlong(CENTER + out * 20, -out), site.Model)
	end
	local function isClear(spot: Vector3): boolean
		local offset = spot - CENTER
		local ring = Vector2.new(offset.X / REACH.X, offset.Z / REACH.Y).Magnitude
		local isOnPath = math.abs(ring - 1) < 0.2 or math.abs(offset.Z) < 9
		local isAtMiddle = Vector2.new(offset.X, offset.Z).Magnitude < 30
		return not isOnPath
			and not isAtMiddle
			and math.abs(offset.X) > 16
			and field.GetHeight(spot.X, spot.Z) > 9
			and WorldRoads.getRoad(network, Vector2.new(spot.X, spot.Z)) > 6
	end
	for index = 4, #loop.Points - 4, 9 do
		local point, side = loop.Points[index], loop.Sides[index]
		local name = if index % 2 == 0 then "StreetLight" else "Bench"
		local toPath = CFrame.lookAlong(point + side * 6.4 - Vector3.yAxis * 0.5, -side)
		WorldProps.place(name, toPath, site.Model)
	end
	for _ = 1, 170 do
		local x, z = random:NextNumber(-230, 230), random:NextNumber(-80, 90)
		local spot = CENTER + Vector3.new(x, 0, z)
		if not isClear(spot) then
			continue
		end
		local foot = Vector3.new(spot.X, field.GetHeight(spot.X, spot.Z), spot.Z)
		local kind = random:NextNumber()
		if kind < 0.4 then
			WorldPlants.palm(foot, random, site.Model)
		elseif kind < 0.5 then
			WorldPlants.plant("ShadeTree", foot, random:NextNumber(0.9, 1.2), random, site.Model)
		elseif kind < 0.58 then
			put(site, "PicnicTable", foot, random:NextInteger(0, 3) * 45)
		else
			local name = if kind < 0.8 then "PinkShrub" else "Shrub"
			WorldPlants.plant(name, foot, random:NextNumber(0.7, 1), random, site.Model)
		end
	end
	-- Boulders hold the point against the sea.
	for x = 1740, 2130, 9 do
		for z = 2330, 2620, 3 do
			if field.GetHeight(x, z) < 1.5 then
				local boulder = script.Parent.Plants.Boulder:Clone()
				boulder:ScaleTo(random:NextNumber(0.35, 0.75))
				local turn = CFrame.Angles(0, random:NextNumber(0, 6), 0)
				boulder:PivotTo(CFrame.new(x, -2.5, z + random:NextNumber(-3, 5)) * turn)
				for _, part in boulder:GetDescendants() do
					if part:IsA("BasePart") then
						part.Anchored = true
					end
				end
				boulder.Parent = site.Model
				break
			end
		end
	end
	WorldSites.finish(site, "BCH-L3", "Park", false, parent)
end

--[[
	Builds both shores. Run it after the terrain is written: it digs the marina's
	basin.
]]
function Module.build(field: Field, network: WorldRoads.Network, parent: Instance)
	local random = Random.new(SEED)
	local shore = findShore(field, network)
	layShoreStrips(shore, parent)
	dressPromenade(shore, parent, random)
	buildAccesses(field, shore, parent)
	plantDunes(field, shore, parent, random)
	dressBeach(field, shore, parent, random)
	buildPleasurePier(shore, parent)
	task.wait()
	local spawns = WorldHarbor.getSpawns(parent, "BCH")
	buildBayMarina(field, network, parent, spawns, random)
	buildBayDock(network, "PierD", 1418, -620, 60, parent, spawns)
	buildBayDock(network, "PierE", 1450, 1860, 52, parent, spawns)
	buildFerryLanding(network, parent, spawns, random)
	buildSouthPark(field, network, parent, random)
end

return Module

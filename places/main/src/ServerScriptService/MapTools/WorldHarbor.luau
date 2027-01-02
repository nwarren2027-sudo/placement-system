--!strict

--[[
	The marina's waterfront: breakwaters, the promenade, piers, moored boats, and the
	slips kept empty for players' boats. Positions are in the marina's world studs; a
	frame carries the same pieces to another shore, where +X still leads out to sea.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldLayout = require("./WorldLayout")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")

type Site = WorldArchitecture.Site
type SizeClass = "Small" | "Medium" | "Large" | "Ferry"
export type Pier = {
	Name: string,
	Z: number,
	From: number,
	To: number,
	Width: number,
	-- How far past the ramp the water gets deep enough for boats.
	Shallow: number?,
	-- Length and width of the slips on each side, north first.
	North: Slips?,
	South: Slips?,
}
type Slips = { Length: number, Width: number, Class: SizeClass, Boats: { string } }

const PROMENADE_Y = 10.6
const PROMENADE_WIDTH = 26
const DECK_Y = 3.2
const FERRY_DECK_Y = 5
const SEABED_Y = -38
const RAMP = 28

-- The seaward edge of the promenade, from north to south.
const EDGE = {
	Vector2.new(-332, 800),
	Vector2.new(-302, 838),
	Vector2.new(-266, 870),
	Vector2.new(-241, 900),
	Vector2.new(-228, 960),
	Vector2.new(-224, 1080),
	Vector2.new(-227, 1140),
	Vector2.new(-234, 1200),
	Vector2.new(-245, 1260),
	Vector2.new(-262, 1300),
	Vector2.new(-304, 1330),
	Vector2.new(-324, 1360),
	Vector2.new(-336, 1412),
}
-- Between these the land ends in a wall; past them the promenade borders sand.
const WALL_NORTH, WALL_SOUTH = 852, 1312

const NORTH_ARM = {
	Vector2.new(-318, 818),
	Vector2.new(-60, 806),
	Vector2.new(66, 822),
	Vector2.new(104, 890),
	Vector2.new(108, 1010),
}
const SOUTH_ARM = {
	Vector2.new(-304, 1345),
	Vector2.new(-60, 1345),
	Vector2.new(66, 1338),
	Vector2.new(104, 1290),
	Vector2.new(106, 1222),
}

const PIERS: { Pier } = {
	{
		Name = "PierA",
		Z = 896,
		From = -241,
		To = -34,
		Width = 8,
		North = {
			Length = 25,
			Width = 13,
			Class = "Small",
			Boats = { "Speedboat", "", "Speedboat", "JetSki", "", "Speedboat" },
		},
		South = {
			Length = 25,
			Width = 13,
			Class = "Small",
			Boats = { "", "Speedboat", "JetSki", "Speedboat", "", "Speedboat", "Speedboat" },
		},
	},
	{
		Name = "PierB",
		Z = 1005,
		From = -226,
		To = -32,
		Width = 10,
		North = {
			Length = 42,
			Width = 17,
			Class = "Medium",
			Boats = { "SailingYacht", "MotorYacht", "", "SailingYacht", "SailingYacht", "" },
		},
		South = {
			Length = 42,
			Width = 17,
			Class = "Medium",
			Boats = { "", "SailingYacht", "MotorYacht", "", "MotorYacht", "SailingYacht" },
		},
	},
	{
		Name = "PierC",
		Z = 1200,
		From = -234,
		To = -36,
		Width = 10,
		North = {
			Length = 42,
			Width = 24,
			Class = "Medium",
			Boats = { "Trawler", "", "MotorYacht", "Trawler", "SailingYacht", "", "MotorYacht" },
		},
	},
}
const FERRY_DOCK = { Z = 1100, From = -224, To = -85, Width = 40 }

const PINK = Color3.fromRGB(206, 158, 140)
const ROSE = Color3.fromRGB(178, 116, 102)
const CREAM = Color3.fromRGB(236, 226, 206)
const STONE = Color3.fromRGB(196, 190, 178)
const WALL = Color3.fromRGB(168, 162, 150)
const TEAK = Color3.fromRGB(166, 126, 88)
const PILING = Color3.fromRGB(104, 82, 64)
const WHITE = Color3.fromRGB(242, 240, 234)
const NAVY = Color3.fromRGB(26, 54, 88)
const GREEN = Color3.fromRGB(38, 122, 92)

local box = WorldArchitecture.box
local cylinder = WorldArchitecture.cylinder
local sign = WorldArchitecture.sign

local Module = {}

Module.PromenadeY = PROMENADE_Y

local function createSite(name: string, frame: CFrame?): Site
	local model = Instance.new("Model")
	model.Name = name
	return {
		Frame = frame or CFrame.identity,
		Width = 0,
		Depth = 0,
		Base = 4,
		Gap = 0,
		Walk = 0,
		WalkDrop = 0,
		Model = model,
	}
end

local function put(site: Site, name: string, position: Vector3, degrees: number): Model
	local spot = CFrame.new(position) * CFrame.Angles(0, math.rad(degrees), 0)
	return WorldProps.place(name, site.Frame * spot, site.Model)
end

-- A walk is laid like a road, with its sides pointing to the right of travel.
local function createWalk(corners: { Vector2 }, y: number): WorldRoads.Road
	const STEP = 6
	local points = {}
	local smoothed = WorldLayout.smoothPoints(corners, false)
	for index = 1, #smoothed - 1 do
		local from, to = smoothed[index], smoothed[index + 1]
		local steps = math.max(math.ceil((to - from).Magnitude / STEP), 1)
		for step = 0, steps - 1 do
			local point = from:Lerp(to, step / steps)
			table.insert(points, Vector3.new(point.X, y, point.Y))
		end
	end
	local last = smoothed[#smoothed]
	table.insert(points, Vector3.new(last.X, y, last.Y))
	local sides = {}
	for index = 1, #points do
		local along = points[math.min(index + 1, #points)] - points[math.max(index - 1, 1)]
		table.insert(sides, along.Unit:Cross(Vector3.yAxis))
	end
	return {
		Name = "Walk",
		Class = "Local",
		Half = 0,
		Walk = 0,
		Points = points,
		Sides = sides,
		HasParking = false,
	}
end

--[[
	The promenade's seaward edge at a z, for paths to aim at.
]]
function Module.getEdge(z: number): number
	for index = 1, #EDGE - 1 do
		local from, to = EDGE[index], EDGE[index + 1]
		if z <= to.Y then
			return from:Lerp(to, math.clamp((z - from.Y) / (to.Y - from.Y), 0, 1)).X
		end
	end
	return EDGE[#EDGE].X
end

local function isAtLanding(z: number): boolean
	for _, pier in PIERS do
		if math.abs(z - pier.Z) < pier.Width / 2 + 2 then
			return true
		end
	end
	return math.abs(z - FERRY_DOCK.Z) < FERRY_DOCK.Width / 2 + 1
end

local function buildPromenade(parent: Instance, random: Random)
	local site = createSite("Promenade")
	local walk = createWalk(EDGE, PROMENADE_Y)
	-- The points run north to south, so their right-hand side is inland.
	local function lay(name: string, lateral: number, width: number, rise: number, color: Color3)
		WorldRoads.layStrip(walk, {
			Name = name,
			Lateral = lateral,
			Width = width,
			Thickness = 3,
			Rise = rise,
			Color = color,
			Material = Enum.Material.Brick,
		}, site.Model)
	end
	lay("PromenadePaving", PROMENADE_WIDTH / 2, PROMENADE_WIDTH, 0, PINK)
	lay("PromenadeBorder", 1.5, 3, 0.05, CREAM)
	lay("PromenadeBorder", PROMENADE_WIDTH - 1.5, 3, 0.05, CREAM)
	lay("PromenadeInlay", PROMENADE_WIDTH / 2, 5, 0.05, ROSE)
	WorldRoads.layStrip(walk, {
		Name = "Seawall",
		Lateral = -1.4,
		Width = 3,
		Thickness = 22,
		Rise = 0.05,
		Color = WALL,
		Material = Enum.Material.Concrete,
		Keep = function(_, point)
			return point.Z > WALL_NORTH and point.Z < WALL_SOUTH
		end,
	}, site.Model)

	const RAIL = 23
	local lastRail = -math.huge
	local travelled = 0
	for index = 2, #walk.Points - 1 do
		local point, inland = walk.Points[index], walk.Sides[index]
		travelled += (point - walk.Points[index - 1]).Magnitude
		local hasWall = point.Z > WALL_NORTH + 6 and point.Z < WALL_SOUTH - 6
		local isClear = not isAtLanding(point.Z)
		local toSea = CFrame.lookAlong(point, -inland)
		if hasWall and travelled - lastRail >= RAIL - 1 then
			local canStand = true
			for reach = -RAIL / 2, RAIL / 2, 2 do
				canStand = canStand and not isAtLanding(point.Z + reach)
			end
			if canStand then
				lastRail = travelled
				WorldProps.place("Railing", toSea * CFrame.new(0, 0, 0.6), site.Model)
			end
		end
		if not isClear then
			continue
		end
		if index % 6 == 0 then
			local spot = point + inland * (PROMENADE_WIDTH - 3)
			WorldPlants.palm(spot, random, site.Model)
		elseif index % 12 == 3 then
			local lamp = toSea * CFrame.new(0, 0, 3.4) * CFrame.Angles(0, math.pi, 0)
			WorldProps.place("StreetLight", lamp, site.Model)
		elseif index % 12 == 9 then
			local seat = toSea * CFrame.new(0, 0, PROMENADE_WIDTH - 4)
			WorldProps.place("Bench", seat, site.Model)
			WorldProps.place("TrashCan", seat * CFrame.new(6, 0, 0), site.Model)
		elseif index % 24 == 14 then
			WorldProps.place("PlanterRound", toSea * CFrame.new(0, 0, 21), site.Model)
		end
	end
	for index, z in { 938, 1052, 1160 } do
		local spot = Vector3.new(Module.getEdge(z) - 20, PROMENADE_Y, z)
		put(site, if index == 2 then "Kiosk" else "HotdogStand", spot, -90)
	end
	site.Model.Parent = parent
end

local function fillRock(walk: WorldRoads.Road, random: Random)
	-- Each layer is narrower than the one below, which leaves sloping sides.
	const LAYERS = {
		{ Bottom = SEABED_Y, Top = -16, Width = 72 },
		{ Bottom = -16, Top = -5, Width = 50 },
		{ Bottom = -5, Top = 3, Width = 36 },
		{ Bottom = 3, Top = 6.2, Width = 24 },
	}
	const REACH = 12
	local terrain = workspace.Terrain
	for index = 1, #walk.Points do
		local point = walk.Points[index]
		local frame = CFrame.lookAlong(point, walk.Sides[index]) * CFrame.Angles(0, math.pi / 2, 0)
		for _, layer in LAYERS do
			local middle = (layer.Bottom + layer.Top) / 2
			terrain:FillBlock(
				frame + Vector3.yAxis * (middle - point.Y),
				Vector3.new(layer.Width, layer.Top - layer.Bottom, REACH),
				Enum.Material.Rock
			)
		end
		if index % 2 == 0 then
			local side = if index % 4 == 0 then 1 else -1
			local foot = point + walk.Sides[index] * side * random:NextNumber(17, 20)
			local center = Vector3.new(foot.X, random:NextNumber(-3, 0), foot.Z)
			terrain:FillBall(center, random:NextNumber(4, 7), Enum.Material.Rock)
		end
	end
end

local function buildBeacon(site: Site, foot: Vector3, color: Color3)
	const HEIGHT = 30
	cylinder(site, "BeaconBase", foot + Vector3.yAxis, 2.4, 16, STONE, Enum.Material.Concrete)
	for band = 0, 4 do
		local y = 2 + (band + 0.5) * HEIGHT / 5
		local shade = if band % 2 == 0 then color else WHITE
		cylinder(site, "BeaconTower", foot + Vector3.yAxis * y, HEIGHT / 5, 9 - band * 0.8, shade)
	end
	local top = foot + Vector3.yAxis * (HEIGHT + 2)
	cylinder(site, "BeaconGallery", top + Vector3.yAxis * 0.4, 0.8, 10, STONE)
	local lamp = cylinder(
		site,
		"BeaconLamp",
		top + Vector3.yAxis * 3,
		4.4,
		4,
		color:Lerp(Color3.new(1, 1, 1), 0.4),
		Enum.Material.Neon
	)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 40
	light.Parent = lamp
	cylinder(site, "BeaconRoof", top + Vector3.yAxis * 5.8, 1.2, 7, color)
end

local function buildArm(name: string, corners: { Vector2 }, parent: Instance, random: Random): Site
	const WALK_Y = 9.4
	const HEAD_RADIUS = 27
	local site = createSite(name)
	local walk = createWalk(corners, WALK_Y)
	fillRock(walk, random)
	local head = walk.Points[#walk.Points]
	local terrain = workspace.Terrain
	for _, layer in { { SEABED_Y, -12, 14 }, { -12, 0, 6 }, { 0, 4, 0 } } do
		local height = layer[2] - layer[1]
		local middle = Vector3.new(head.X, layer[1] + height / 2, head.Z)
		local radius = HEAD_RADIUS + layer[3]
		terrain:FillCylinder(CFrame.new(middle), height, radius, Enum.Material.Rock)
	end
	-- The first stretch slopes down from the promenade.
	const SLOPE = 8
	for index = 1, SLOPE do
		local rise = (PROMENADE_Y - WALK_Y) * (1 - (index - 1) / SLOPE)
		walk.Points[index] += Vector3.yAxis * rise
	end
	for side = -1, 1 do
		local isBorder = side ~= 0
		WorldRoads.layStrip(walk, {
			Name = "BreakwaterWalk",
			Lateral = side * 6,
			Width = if isBorder then 2 else 14,
			Thickness = 3,
			Rise = if isBorder then 0.05 else 0,
			Color = if isBorder then CREAM else PINK,
			Material = Enum.Material.Brick,
		}, site.Model)
	end
	cylinder(
		site,
		"Lookout",
		Vector3.new(head.X, WALK_Y - 1.4, head.Z),
		3,
		HEAD_RADIUS * 2 - 6,
		CREAM,
		Enum.Material.Concrete
	)
	for index = 6, #walk.Points - 6 do
		local point, side = walk.Points[index], walk.Sides[index]
		local out = if index % 2 == 0 then side else -side
		if index % 8 == 0 then
			local foot = CFrame.lookAlong(point + out * 6, -out)
			WorldProps.place("StreetLight", foot, site.Model)
		elseif index % 8 == 5 then
			WorldProps.place("Bench", CFrame.lookAlong(point + out * 5.6, -out), site.Model)
		elseif index % 8 == 2 then
			WorldPlants.palm(point + out * 9.4 - Vector3.yAxis * 2, random, site.Model)
		end
		if index % 5 == 0 then
			local boulder = script.Parent.Plants.Boulder:Clone()
			boulder:ScaleTo(random:NextNumber(0.35, 0.6))
			local spot = point - out * random:NextNumber(17, 21)
			local turn = CFrame.Angles(0, random:NextNumber(0, 6), 0)
			boulder:PivotTo(CFrame.new(spot.X, -4, spot.Z) * turn)
			for _, part in boulder:GetDescendants() do
				if part:IsA("BasePart") then
					part.Anchored = true
				end
			end
			boulder.Parent = site.Model
		end
	end
	site.Model.Parent = parent
	return site
end

local function layDeck(site: Site, from: Vector3, to: Vector3, width: number)
	const THICKNESS = 1.2
	local deck = box(
		site,
		"PierDeck",
		Vector3.zero,
		Vector3.new(width, THICKNESS, (to - from).Magnitude + 0.3),
		TEAK,
		Enum.Material.WoodPlanks
	)
	deck.CFrame = site.Frame
		* CFrame.lookAt(from:Lerp(to, 0.5), to)
		* CFrame.new(0, -THICKNESS / 2, 0)
end

-- Slopes east from a deck's end into the water, so that swimmers can walk out.
local function buildSwimRamp(site: Site, top: Vector3)
	const FOOT_Y = -5
	const RUN = 1.7
	local drop = top.Y - FOOT_Y
	layDeck(site, top, top + Vector3.new(drop * RUN, -drop, 0), 6)
end

local function buildPile(site: Site, x: number, z: number, top: number)
	local height = top - SEABED_Y
	local middle = Vector3.new(x, SEABED_Y + height / 2, z)
	cylinder(site, "Piling", middle, height, 1.6, PILING, Enum.Material.Wood)
	cylinder(site, "PilingCap", Vector3.new(x, top + 0.15, z), 0.3, 1.9, WHITE)
end

local function markSpawn(cframe: CFrame, class: SizeClass, size: Vector2, parent: Instance)
	-- Open water a boat of this size can appear in, with its bow at the part's front.
	local marker = WorldRoads.createBox(
		"BoatSpawn",
		Vector3.new(size.X, 1, size.Y),
		cframe,
		Color3.fromRGB(80, 200, 255)
	)
	marker.Transparency = 1
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker:SetAttribute(
		"SpawnId",
		string.format(
			"%s-BS-%02d",
			tostring(parent:GetAttribute("Prefix")),
			#parent:GetChildren() + 1
		)
	)
	marker:SetAttribute("SizeClass", class)
	marker:SetAttribute("MaxBeam", size.X)
	marker:SetAttribute("MaxLength", size.Y)
	marker.Parent = parent
end

local function buildSlips(site: Site, pier: Pier, slips: Slips, side: number, spawns: Instance)
	const FINGER = 3
	local start = pier.From + RAMP + 8 + (pier.Shallow or 0)
	local count = (pier.To - start) // slips.Width
	local edge = pier.Z + side * pier.Width / 2
	local bow = if side == -1 then 0 else math.pi
	for index = 0, count do
		local x = start + index * slips.Width
		-- A finger dock between every two slips, and only pilings between the rest.
		if index % 2 == 0 then
			local tip = Vector3.new(x, DECK_Y, edge + side * slips.Length * 0.8)
			layDeck(site, Vector3.new(x, DECK_Y, edge), tip, FINGER)
			buildPile(site, x, tip.Z + side * 0.9, DECK_Y + 3)
		else
			buildPile(site, x, edge + side * slips.Length, DECK_Y + 3)
		end
		if index == count then
			break
		end
		local middleX = x + slips.Width / 2
		local boat = slips.Boats[index % #slips.Boats + 1]
		local function getBerth(berthX: number): CFrame
			return site.Frame
				* CFrame.new(berthX, 0, edge + side * (slips.Length / 2 + 1.5))
				* CFrame.Angles(0, bow, 0)
		end
		if boat == "" then
			-- Clear of the finger on one side and the piling on the other.
			local size = Vector2.new(slips.Width - FINGER - 0.5, slips.Length - 1)
			local shift = if index % 2 == 0 then 0.4 else -0.4
			markSpawn(getBerth(middleX + shift), slips.Class, size, spawns)
		else
			WorldProps.place(boat, getBerth(middleX), site.Model)
		end
		-- The power post by the slip carries its number.
		local post = Vector3.new(middleX, DECK_Y, edge - side * 0.8)
		box(site, "SlipPost", post + Vector3.yAxis * 1.5, Vector3.new(0.9, 3, 0.9), WHITE)
		local label = `{pier.Name:sub(-1)}{index + 1}{if side == -1 then "N" else "S"}`
		sign(
			site,
			label,
			post + Vector3.new(0, 2.4, -side * 0.5),
			Vector2.new(1.6, 0.9),
			if boat == "" then GREEN else NAVY,
			WHITE,
			side == -1
		)
	end
end

local function buildPier(pier: Pier, parent: Instance, spawns: Instance, frame: CFrame?): Site
	local site = createSite(pier.Name, frame)
	local foot = Vector3.new(pier.From, PROMENADE_Y, pier.Z)
	local low = Vector3.new(pier.From + RAMP, DECK_Y, pier.Z)
	layDeck(site, foot, low, pier.Width)
	layDeck(site, low, Vector3.new(pier.To, DECK_Y, pier.Z), pier.Width)
	for _, side in { -1, 1 } do
		local rail = box(
			site,
			"RampRail",
			Vector3.zero,
			Vector3.new(0.4, 3.2, (low - foot).Magnitude),
			WHITE,
			Enum.Material.Metal
		)
		rail.CFrame = site.Frame
			* CFrame.lookAt(foot:Lerp(low, 0.5), low)
			* CFrame.new(side * (pier.Width / 2 - 0.3), 1.6, 0)
		buildPile(site, pier.From + RAMP, pier.Z + side * (pier.Width / 2 + 0.8), DECK_Y + 4)
		buildPile(site, pier.To - 1, pier.Z + side * (pier.Width / 2 + 0.8), DECK_Y + 4)
	end
	if pier.North then
		buildSlips(site, pier, pier.North, -1, spawns)
	end
	if pier.South then
		buildSlips(site, pier, pier.South, 1, spawns)
	end
	buildSwimRamp(site, Vector3.new(pier.To, DECK_Y, pier.Z))
	put(site, "StreetLight", Vector3.new(pier.To - 2, DECK_Y, pier.Z), 90)
	-- The gate stands over the head of the ramp.
	for _, side in { -1, 1 } do
		local post = Vector3.new(pier.From - 1, PROMENADE_Y + 5.5, pier.Z + side * pier.Width / 2)
		box(site, "GatePost", post, Vector3.new(0.9, 11, 0.9), WHITE)
	end
	local board = createSite("GateSign")
	board.Frame = site.Frame
		* CFrame.lookAlong(Vector3.new(pier.From - 1, PROMENADE_Y + 9.6, pier.Z), -Vector3.xAxis)
	board.Model = site.Model
	sign(board, `Pier {pier.Name:sub(-1)}`, Vector3.zero, Vector2.new(pier.Width, 2.2), NAVY, CREAM)
	site.Model.Parent = parent
	return site
end

-- Two berths along the south side of pier C, for boats too long for a slip.
local function buildYachtBerths(parent: Instance, spawns: Instance)
	local site = createSite("YachtBerths")
	local pier = PIERS[3]
	local edge = pier.Z + pier.Width / 2
	for index, x in { -78, -160 } do
		local spot = CFrame.new(x, 0, edge + 11.6) * CFrame.Angles(0, -math.pi / 2, 0)
		if index == 1 then
			WorldProps.place("LuxuryYacht", spot, site.Model)
			local plank = Vector3.new(x - 27, DECK_Y, edge - 1)
			layDeck(site, plank, plank + Vector3.new(0, 1.7, 4.4), 4)
		else
			markSpawn(spot, "Large", Vector2.new(19, 74), spawns)
		end
		for _, reach in { -38, 38 } do
			buildPile(site, x + reach, edge + 0.9, DECK_Y + 3)
		end
	end
	site.Model.Parent = parent
end

local function buildSuperyacht(arm: Site)
	local yacht = CFrame.new(-66, 0, 1299) * CFrame.Angles(0, -math.pi / 2, 0)
	WorldProps.place("Superyacht", yacht, arm.Model)
	-- The gangway comes down from the breakwater onto the stern deck.
	local shore = Vector3.new(-126, 9.4, 1339)
	local aboard = Vector3.new(-126, 6, 1317)
	layDeck(arm, shore, aboard, 6)
	for _, side in { -1, 1 } do
		local rail = box(
			arm,
			"GangwayRail",
			Vector3.zero,
			Vector3.new(0.3, 3, (shore - aboard).Magnitude),
			WHITE,
			Enum.Material.Metal
		)
		rail.CFrame = CFrame.lookAt(shore:Lerp(aboard, 0.5), aboard)
			* CFrame.new(side * 2.8, 1.5, 0)
	end
end

--[[
	The front name reads from the land and the back name from the water.
]]
function Module.buildFerryDock(
	name: string,
	front: string,
	back: string,
	parent: Instance,
	spawns: Instance,
	frame: CFrame?
)
	const DOCK = FERRY_DOCK
	local site = createSite(name, frame)
	local half = DOCK.Width / 2
	local foot = Vector3.new(DOCK.From, PROMENADE_Y, DOCK.Z)
	local low = Vector3.new(DOCK.From + RAMP, FERRY_DECK_Y, DOCK.Z)
	layDeck(site, foot, low, DOCK.Width)
	layDeck(site, low, Vector3.new(DOCK.To, FERRY_DECK_Y, DOCK.Z), DOCK.Width)
	for x = DOCK.From + 4, DOCK.To, 22 do
		for _, side in { -1, 1 } do
			local top = if x < DOCK.From + RAMP then PROMENADE_Y else FERRY_DECK_Y + 3
			buildPile(site, x, DOCK.Z + side * (half + 0.6), top)
		end
	end
	-- The south side and the end stay open for boats to tie up.
	for x = DOCK.From + RAMP + 12, DOCK.To - 12, 23 do
		put(site, "Railing", Vector3.new(x, FERRY_DECK_Y, DOCK.Z - half + 0.8), 0)
	end
	for _, x in { -170, -122 } do
		put(site, "BusStop", Vector3.new(x, FERRY_DECK_Y, DOCK.Z - half + 7), 180).Name =
			"FerryShelter"
		put(site, "PlanterLong", Vector3.new(x + 22, FERRY_DECK_Y, DOCK.Z - half + 4), 180)
	end
	for _, x in { -188, -146, -98 } do
		put(site, "StreetLight", Vector3.new(x, FERRY_DECK_Y, DOCK.Z - half + 2.4), 180)
		put(site, "Bench", Vector3.new(x + 6, FERRY_DECK_Y, DOCK.Z - 3), 180)
	end
	put(site, "Kiosk", Vector3.new(-190, FERRY_DECK_Y, DOCK.Z - half + 8), 180)
	put(site, "TrashCan", Vector3.new(-184, FERRY_DECK_Y, DOCK.Z - half + 6), 180)
	buildSwimRamp(site, Vector3.new(DOCK.To, FERRY_DECK_Y, DOCK.Z - 12))
	for _, side in { -1, 1 } do
		local post = Vector3.new(DOCK.From - 1, PROMENADE_Y + 7, DOCK.Z + side * 16)
		box(site, "GatePost", post, Vector3.new(1.4, 14, 1.4), WHITE)
	end
	local gate = createSite("Gate")
	gate.Model = site.Model
	gate.Frame = site.Frame
		* CFrame.lookAlong(Vector3.new(DOCK.From - 1, PROMENADE_Y + 12, DOCK.Z), -Vector3.xAxis)
	sign(gate, front, Vector3.zero, Vector2.new(33, 3.4), NAVY, CREAM)
	sign(gate, back, Vector3.new(0, 0, 0.5), Vector2.new(33, 3.4), NAVY, CREAM, true)
	markSpawn(
		site.Frame * CFrame.new(-122, 0, DOCK.Z + half + 13) * CFrame.Angles(0, -math.pi / 2, 0),
		"Ferry",
		Vector2.new(22, 70),
		spawns
	)
	site.Model:SetAttribute("ReservedFor", "FerryTerminal")
	site.Model.Parent = parent
end

--[[
	A private dock from this point behind a beach out to deep water, with a boat on
	one side and a reserved berth on the other. It slopes down as far as lowX, and
	then runs level to tipX.
]]
function Module.buildPrivateDock(
	start: Vector3,
	lowX: number,
	tipX: number,
	parent: Instance,
	frame: CFrame?
)
	local z = start.Z
	local site = createSite("PrivateDock", frame)
	local low = Vector3.new(lowX, FERRY_DECK_Y, z)
	local tip = Vector3.new(tipX, FERRY_DECK_Y, z)
	layDeck(site, start, low, 7)
	layDeck(site, low, tip, 7)
	layDeck(site, tip + Vector3.new(4, 0, -13), tip + Vector3.new(4, 0, 13), 9)
	for x = lowX, tipX, 24 do
		for _, side in { -1, 1 } do
			buildPile(site, x, z + side * 4, FERRY_DECK_Y + 2)
		end
	end
	-- At the two ends, which leaves the way to the swim ramp clear.
	put(site, "Lounger", tip + Vector3.new(4, 0, -11.2), -90)
	put(site, "UmbrellaTable", tip + Vector3.new(4, 0, 9), 0)
	buildSwimRamp(site, tip + Vector3.new(8.5, 0, -8))
	local function getBerth(offset: number): CFrame
		return site.Frame * CFrame.new(tipX - 24, 0, z + offset) * CFrame.Angles(0, -math.pi / 2, 0)
	end
	WorldProps.place("MotorYacht", getBerth(-10.6), site.Model)
	markSpawn(getBerth(11.6), "Medium", Vector2.new(13, 42), Module.getSpawns(parent))
	site.Model:SetAttribute("ReservedFor", "PlayerHousing")
	site.Model.Parent = parent
end

--[[
	The folder of reserved berths, made on first use. Prefix starts their ids.
]]
function Module.getSpawns(parent: Instance, prefix: string?): Instance
	local existing = parent:FindFirstChild("BoatSpawns")
	if existing then
		return existing
	end
	local spawns = Instance.new("Folder")
	spawns.Name = "BoatSpawns"
	spawns:SetAttribute("Prefix", prefix or "MAR")
	spawns.Parent = parent
	return spawns
end

Module.buildPier = buildPier
Module.buildPile = buildPile
Module.buildSwimRamp = buildSwimRamp
Module.createSite = createSite
Module.createWalk = createWalk
Module.layDeck = layDeck
Module.markSpawn = markSpawn
Module.put = put

--[[
	Builds everything on the water. Run it after the terrain is written: the
	breakwaters are part of it.
]]
function Module.build(parent: Instance, random: Random)
	local spawns = Module.getSpawns(parent)
	local north = buildArm("NorthBreakwater", NORTH_ARM, parent, random)
	local northHead = NORTH_ARM[#NORTH_ARM]
	buildBeacon(north, Vector3.new(northHead.X, 9.4, northHead.Y), Color3.fromRGB(48, 150, 96))
	local south = buildArm("SouthBreakwater", SOUTH_ARM, parent, random)
	local southHead = SOUTH_ARM[#SOUTH_ARM]
	put(south, "Gazebo", Vector3.new(southHead.X, 9.4, southHead.Y), 180)
	buildSuperyacht(south)
	buildPromenade(parent, random)
	for _, pier in PIERS do
		buildPier(pier, parent, spawns)
	end
	buildYachtBerths(parent, spawns)
	Module.buildFerryDock("MarinaFerryDock", "Solmare Ferry Dock", "Solmare Marina", parent, spawns)
	local channel = createSite("ChannelBuoys")
	for _, x in { 150, 230, 310 } do
		for _, z in { 1066, 1168 } do
			put(channel, "Buoy", Vector3.new(x, 0, z), 0)
		end
	end
	channel.Model.Parent = parent
end

return Module

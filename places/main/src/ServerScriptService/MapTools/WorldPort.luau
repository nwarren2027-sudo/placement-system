--!strict

--[[
	The cargo port on the bay: a concrete quay with ship cranes, a moored container
	ship, a fenced container yard, and a free berth with sheds for later missions.
	Everything is placed in world X and Z, with Y measured from the quay's surface.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldKit = require("./WorldKit")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")
const WorldSites = require("./WorldSites")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site
export type Built = { Yards: { Site } }

-- Just under the turnarounds, which lie on it, so trucks roll straight on.
const QUAY_Y = 10.96
const EDGE_X = -150
const NORTH_Z, SOUTH_Z = 2120, 2800
const SHIP = Vector3.new(-98, -26.5, 2400)
const SHIP_DECK = 44.4 -- above the ship's keel
const MAIN_GATE = Vector3.new(-338, 0, 2563)
const NORTH_GATE = Vector3.new(-310, 0, 2122)
const LANE = 30

const CONCRETE = Color3.fromRGB(150, 150, 146)
const DARK = Color3.fromRGB(46, 48, 52)
const YELLOW = Color3.fromRGB(236, 184, 44)
const NAVY = Color3.fromRGB(28, 58, 92)
const CREAM = Color3.fromRGB(250, 244, 228)

local box = WorldArchitecture.box
local sign = WorldArchitecture.sign

local Module = {}

Module.QuayY = QUAY_Y

local function put(site: Site, name: string, x: number, z: number, degrees: number, y: number?)
	local spot = CFrame.new(x, y or 0, z) * CFrame.Angles(0, math.rad(degrees), 0)
	return WorldProps.place(name, site.Frame * spot, site.Model)
end

local function mark(site: Site, center: Vector3, size: Vector3, color: Color3)
	local line = box(site, "YardLine", center, size, color)
	line.CanCollide = false
	line.CastShadow = false
end

local function createSite(name: string): Site
	local model = Instance.new("Model")
	model.Name = name
	return {
		Frame = CFrame.new(0, QUAY_Y, 0),
		Width = 0,
		Depth = 0,
		Base = 4,
		Gap = 0,
		Walk = 0,
		WalkDrop = 0,
		Model = model,
	}
end

-- The street that runs behind the container yard.
local function getBackRoad(network: WorldRoads.Network): WorldRoads.Road
	local _, _, _, road = WorldRoads.getRoad(network, Vector2.new(-436, 2344))
	if not road then
		error("The road behind the port is missing")
	end
	return road
end

-- Where a road that runs roughly north to south crosses z.
local function getX(road: WorldRoads.Road, z: number): number
	local best = road.Points[1]
	for _, point in road.Points do
		if math.abs(point.Z - z) < math.abs(best.Z - z) then
			best = point
		end
	end
	return best.X
end

--[[
	Paves every cell of flat ground by the water that is not a road, in the fewest
	slabs that rows of equal width allow.
]]
local function pave(site: Site, field: WorldTerrain.Field, network: WorldRoads.Network)
	const CELL, THICKNESS = 10, 4
	local back = getBackRoad(network)
	local function isPaved(x: number, z: number): boolean
		local isNorth = z < 2540
		if x < (if isNorth then -500 else -470) or (isNorth and z < NORTH_Z) then
			return false
		end
		-- The customs house stands outside the fence.
		if not isNorth and z < 2820 and x < -386 then
			return false
		end
		for _, dx in { -CELL / 2, CELL / 2 } do
			for _, dz in { -CELL / 2, CELL / 2 } do
				local corner = Vector2.new(x + dx, z + dz)
				if field.GetHeight(corner.X, corner.Y) < 9 then
					return false
				end
				local edge, _, _, road = WorldRoads.getRoad(network, corner)
				local turnaround = road and road.CulDeSac
				local isAtTurnaround = turnaround
					and (Vector2.new(turnaround.X, turnaround.Z) - corner).Magnitude < 60
				-- The land beyond the crossing road belongs to the lots there.
				if edge < -5 and not isAtTurnaround then
					return false
				end
				if isNorth and corner.X < getX(back, corner.Y) then
					return false
				end
			end
		end
		return true
	end
	local open: { [string]: { From: number, To: number, Start: number } } = {}
	local function close(key: string, last: number)
		local run = open[key]
		open[key] = nil
		local size = Vector3.new(run.To - run.From, THICKNESS, last - run.Start)
		local center = Vector3.new((run.From + run.To) / 2, -THICKNESS / 2, (last + run.Start) / 2)
		box(site, "QuayPaving", center, size, CONCRETE, Enum.Material.Concrete)
	end
	for z = NORTH_Z, 3010, CELL do
		local row: { [string]: boolean } = {}
		local from: number? = nil
		for x = -500, EDGE_X - 20, CELL do
			local paved = z < 3010 and x < EDGE_X - 25 and isPaved(x + CELL / 2, z + CELL / 2)
			if paved and not from then
				from = x
			elseif from and not paved then
				local key = `{from}:{x}`
				row[key] = true
				if not open[key] then
					open[key] = { From = from, To = x, Start = z }
				end
				from = nil
			end
		end
		local ended = {}
		for key in open do
			if not row[key] then
				table.insert(ended, key)
			end
		end
		for _, key in ended do
			close(key, z)
		end
	end
end

local function buildQuayWall(site: Site)
	const WIDTH, BOTTOM = 30, -30
	local length, middle = SOUTH_Z - NORTH_Z, (SOUTH_Z + NORTH_Z) / 2
	box(
		site,
		"QuayWall",
		Vector3.new(EDGE_X - WIDTH / 2, BOTTOM / 2, middle),
		Vector3.new(WIDTH, -BOTTOM, length),
		CONCRETE,
		Enum.Material.Concrete
	)
	box(
		site,
		"QuayEdge",
		Vector3.new(EDGE_X - 0.8, 0.3, middle),
		Vector3.new(1.6, 0.6, length),
		YELLOW,
		Enum.Material.Concrete
	)
	for z = NORTH_Z + 20, SOUTH_Z - 20, 40 do
		local bollard = Vector3.new(EDGE_X - 5, 1.2, z)
		WorldArchitecture.cylinder(site, "Bollard", bollard, 2.4, 2, DARK, Enum.Material.Metal)
		local fender = Vector3.new(EDGE_X + 1.4, -5, z + 20)
		WorldArchitecture.cylinder(site, "Fender", fender, 9, 3, DARK, Enum.Material.Rubber)
	end
	for _, x in { -162, -282 } do
		mark(
			site,
			Vector3.new(x, 0.06, middle),
			Vector3.new(0.8, 0.12, length - 20),
			Color3.fromRGB(92, 88, 84)
		)
	end
	-- Truck lanes under the cranes.
	for _, x in { -192, -222, -252 } do
		for z = NORTH_Z + 15, SOUTH_Z - 15, 24 do
			mark(site, Vector3.new(x, 0.06, z), Vector3.new(0.6, 0.1, 12), CREAM)
		end
	end
	for z = NORTH_Z + 40, SOUTH_Z - 40, 80 do
		if math.abs(z - MAIN_GATE.Z) > 34 then
			put(site, "StreetLight", -294, z, -90)
		end
	end
end

-- Hangs a container from a crane, over the ship.
local function hangLoad(site: Site, position: Vector3, top: number, random: Random)
	WorldProps.container(
		site.Frame * CFrame.new(position) * CFrame.Angles(0, math.pi / 2, 0),
		random,
		site.Model
	)
	local size = WorldProps.ContainerSize
	for _, side in { -1, 1 } do
		for _, half in { -1, 1 } do
			local foot = position + Vector3.new(side * size.Z * 0.35, size.Y, half * size.X * 0.4)
			local cable = box(
				site,
				"Cable",
				Vector3.new(foot.X, (foot.Y + top) / 2, foot.Z),
				Vector3.new(0.3, top - foot.Y, 0.3),
				DARK,
				Enum.Material.Metal
			)
			cable.CanCollide = false
		end
	end
end

local function buildCranes(landmarks: Instance, random: Random)
	for _, name in { "PortCraneNorth", "PortCraneSouth" } do
		local block = landmarks:FindFirstChild(name)
		if not block then
			error(`Landmarks has no block named {name}`)
		end
		block:Destroy()
	end
	local north = createSite("PortCraneNorth")
	for _, z in { 2262, 2376 } do
		put(north, "QuayCrane", -222, z, 0)
	end
	hangLoad(north, Vector3.new(-128, 62, 2262), 104, random)
	hangLoad(north, Vector3.new(-192, 14, 2376), 104, random)
	WorldSites.finish(north, "IND-L1", "PortCranes", false, landmarks)

	local south = createSite("PortCraneSouth")
	put(south, "PortCrane", -176, 2700, 90)
	WorldSites.finish(south, "IND-L2", "PortCranes", false, landmarks)
end

local function buildShip(parent: Instance, random: Random)
	const BAY, ACROSS = 50, 11.7
	local site = createSite("MV Solmare Star")
	put(site, "CargoShip", SHIP.X, SHIP.Z, 0, SHIP.Y)
	local deck = SHIP.Y + SHIP_DECK
	for bay = 0, 4 do
		for column = -3, 3 do
			-- The bow is narrower than the rest of the ship.
			if bay == 0 and math.abs(column) == 3 then
				continue
			end
			for tier = 1, random:NextInteger(1, 4) do
				local spot = Vector3.new(
					SHIP.X + column * ACROSS,
					deck + (tier - 1) * WorldProps.ContainerSize.Y,
					SHIP.Z - 160 + bay * BAY
				)
				WorldProps.container(
					site.Frame * CFrame.new(spot) * CFrame.Angles(0, math.pi / 2, 0),
					random,
					site.Model
				)
			end
		end
	end
	-- The gangway climbs along the quay, then crosses over to the deck.
	const LENGTH, WIDTH = 56, 6
	local z, x = SHIP.Z + 82, EDGE_X - 5
	local foot = Vector3.new(x, 0, z + WIDTH / 2 + LENGTH)
	local head = Vector3.new(x, deck, z + WIDTH / 2)
	local ramp = box(
		site,
		"Gangway",
		Vector3.zero,
		Vector3.new(WIDTH, 0.8, (head - foot).Magnitude),
		DARK,
		Enum.Material.DiamondPlate
	)
	ramp.CFrame = site.Frame * CFrame.lookAt(foot:Lerp(head, 0.5), head)
	local landing = Vector3.new(x + 6, deck - 0.1, z)
	box(site, "Gangway", landing, Vector3.new(24, 0.8, WIDTH), DARK, Enum.Material.DiamondPlate)
	for _, side in { -1, 1 } do
		local rail = box(
			site,
			"GangwayRail",
			Vector3.zero,
			Vector3.new(0.3, 3, ramp.Size.Z),
			YELLOW,
			Enum.Material.Metal
		)
		rail.CFrame = ramp.CFrame * CFrame.new(side * WIDTH / 2, 1.9, 0)
		rail.Transparency = 0.35
	end
	for _, post in { landing.X - 11, landing.X } do
		box(
			site,
			"GangwayPost",
			Vector3.new(post - 1, deck / 2, z),
			Vector3.new(0.8, deck, 0.8),
			DARK,
			Enum.Material.Metal
		)
	end
	WorldSites.finish(site, "IND-S1", "CargoShip", true, parent)
end

--[[
	A tall mesh fence through the points, which are measured from the site's middle.
]]
function Module.buildFence(site: Site, points: { Vector3 })
	const PIECE, HEIGHT = 30, 9
	const STEEL = Color3.fromRGB(128, 132, 134)
	for index = 2, #points do
		local from, to = points[index - 1], points[index]
		local count = math.max(math.ceil((to - from).Magnitude / PIECE), 1)
		for piece = 1, count do
			local start, finish = from:Lerp(to, (piece - 1) / count), from:Lerp(to, piece / count)
			local length = (finish - start).Magnitude
			local center = CFrame.lookAt(start:Lerp(finish, 0.5), finish)
			local mesh = box(
				site,
				"FenceMesh",
				Vector3.zero,
				Vector3.new(0.15, HEIGHT - 0.6, length),
				STEEL,
				Enum.Material.DiamondPlate
			)
			mesh.CFrame = site.Frame * center * CFrame.new(0, HEIGHT / 2, 0)
			mesh.Transparency = 0.6
			mesh.CastShadow = false
			local rail = box(
				site,
				"FenceRail",
				Vector3.zero,
				Vector3.new(0.35, 0.35, length),
				STEEL,
				Enum.Material.Metal
			)
			rail.CFrame = site.Frame * center * CFrame.new(0, HEIGHT, 0)
			local post = start + Vector3.yAxis * HEIGHT / 2
			box(site, "FencePost", post, Vector3.new(0.6, HEIGHT, 0.6), STEEL, Enum.Material.Metal)
		end
		local last = to + Vector3.yAxis * HEIGHT / 2
		box(site, "FencePost", last, Vector3.new(0.6, HEIGHT, 0.6), STEEL, Enum.Material.Metal)
	end
end
local buildFence = Module.buildFence

--[[
	A gate over a road. Its frame looks along the way in, and trucks pass on both
	sides of the booth in the middle.
]]
local function buildGate(site: Site, frame: CFrame, width: number, text: string)
	const HEIGHT = 24
	local gate = table.clone(site)
	gate.Frame = site.Frame * frame
	for _, side in { -1, 1 } do
		box(
			gate,
			"GatePost",
			Vector3.new(side * width / 2, HEIGHT / 2, 0),
			Vector3.new(2.4, HEIGHT, 2.4),
			NAVY,
			Enum.Material.Metal
		)
		put(gate, "RoadBarrier", side * (width / 2 - 4), -4, 0)
		put(gate, "Cone", side * (width / 2 - 4), -8, 0)
	end
	box(
		gate,
		"GateBeam",
		Vector3.new(0, HEIGHT - 2, 0),
		Vector3.new(width + 2.4, 4, 1.6),
		NAVY,
		Enum.Material.Metal
	)
	for _, isBack in { false, true } do
		local z = if isBack then -1 else 1
		sign(
			gate,
			text,
			Vector3.new(0, HEIGHT - 2, z),
			Vector2.new(width - 8, 3.4),
			NAVY,
			CREAM,
			not isBack
		)
	end
end

--[[
	The fence follows the road behind the yard, from the north gate to the main one.
]]
local function getRoadFence(network: WorldRoads.Network): { Vector3 }
	local points = { Vector3.new(NORTH_GATE.X - 18, 0, NORTH_GATE.Z) }
	local road = getBackRoad(network)
	local side = {}
	for index = 1, #road.Points, 4 do
		local outward = road.Sides[index]
		if outward.X < 0 then
			outward = -outward
		end
		local spot = road.Points[index] + outward * (road.Half + road.Walk + 3)
		if spot.Z > NORTH_Z + 4 and spot.Z < 2470 then
			table.insert(side, Vector3.new(spot.X, 0, spot.Z))
		end
	end
	table.sort(side, function(a, b)
		return a.Z < b.Z
	end)
	table.move(side, 1, #side, #points + 1, points)
	-- Then along the street in, as far as the gate.
	local _, _, _, street = WorldRoads.getRoad(network, Vector2.new(-373, 2559))
	if street then
		local last = {}
		for index = 1, #street.Points, 4 do
			local outward = street.Sides[index]
			if outward.Z > 0 then
				outward = -outward
			end
			local spot = street.Points[index] + outward * (street.Half + street.Walk + 3)
			if spot.X > -458 and spot.X < MAIN_GATE.X - 4 then
				table.insert(last, Vector3.new(spot.X, 0, spot.Z))
			end
		end
		table.sort(last, function(a, b)
			return a.X < b.X
		end)
		table.move(last, 1, #last, #points + 1, points)
	end
	table.insert(points, MAIN_GATE + Vector3.new(0, 0, -28))
	return points
end

local function buildYard(site: Site, network: WorldRoads.Network, random: Random)
	const ROWS = 5
	local back = getBackRoad(network)
	local size = WorldProps.ContainerSize
	local depth = ROWS * (size.Z + 0.6)
	local function isInYard(x: number, z: number): boolean
		for _, dx in { -1, 0, 1 } do
			for _, dz in { -1, 0, 1 } do
				local point = Vector2.new(x + dx * size.X / 2, z + dz * depth / 2)
				if WorldRoads.getRoad(network, point) < 14 then
					return false
				end
			end
		end
		return x + size.X / 2 < -300
	end
	-- Between the fence and the crane lanes, with room for a truck between blocks.
	for z = 2172, 2520, depth + LANE do
		for x = -324, -470, -(size.X + LANE) do
			-- The road curves away to the west, so only these are inside it.
			if isInYard(x, z) and x > getX(back, z) then
				local spot = CFrame.new(x, 0, z)
				WorldProps.containerBlock(site.Frame * spot, ROWS, 4, random, site.Model)
			end
		end
	end
	put(site, "ReachStacker", -291, 2318, 0)
	put(site, "SemiTruck", -207, 2210, 0)
	put(site, "SemiTruck", -237, 2330, 180)
	put(site, "SemiTruck", -207, 2520, 0)
	put(site, "Forklift", -290, 2440, 20)
end

-- Loose cargo on the free berth, south of the gate.
local function buildBerth(site: Site, random: Random)
	for z = 2650, 2780, 62 do
		WorldProps.containerBlock(site.Frame * CFrame.new(-346, 0, z), 3, 3, random, site.Model)
	end
	const CARGO = { "CargoCrate", "CargoCrateLong", "StreetBarrel", "CargoCrate", "BoxSmall" }
	for row = 0, 3 do
		for column = 0, 3 do
			local x, z = -262 - column * 9, 2722 + row * 18
			put(site, "Pallet", x, z, 0)
			put(site, CARGO[random:NextInteger(1, #CARGO)], x, z, random:NextInteger(-12, 12), 1)
		end
	end
	put(site, "Forklift", -300, 2740, -90)
	put(site, "SemiTruck", -300, 2660, 0)
	put(site, "PickupWhite", -302, 2778, 0)
	sign(site, "BERTH 2", Vector3.new(-172, 0.2, 2760), Vector2.new(20, 6), CONCRETE, CREAM)
	put(site, "TrashCan", -296, 2700, 0)
end

local SHEDS = {
	{ Name = "Quay Shed A", X = -330, Z = 2868, Width = 90, ReservedFor = "Business" },
	{ Name = "Quay Shed B", X = -330, Z = 2966, Width = 75, ReservedFor = "Mission" },
}

--[[
	Two sheds that open onto the quay. The second stands dark and nearly empty.
]]
local function buildSheds(parent: Instance, random: Random)
	for index, shed in SHEDS do
		local site = createSite(shed.Name)
		site.Frame = CFrame.lookAlong(Vector3.new(shed.X, QUAY_Y + 0.1, shed.Z), Vector3.xAxis)
		site.Width, site.Depth = shed.Width, 60
		box(
			site,
			"Foundation",
			Vector3.new(0, -2, 0),
			Vector3.new(site.Width + 2, 4, site.Depth + 2),
			CONCRETE,
			Enum.Material.Concrete
		)
		local isDark = shed.ReservedFor == "Mission"
		local wall = if isDark then Color3.fromRGB(104, 84, 74) else Color3.fromRGB(96, 122, 138)
		local built = WorldKit.build(site, {
			Ground = "E",
			Upper = "E",
			Floors = 1,
			Garages = 2,
			Look = {
				Wall = wall,
				Ground = wall:Lerp(DARK, 0.25),
				Trim = Color3.fromRGB(190, 190, 184),
				Accent = YELLOW,
			},
		})
		WorldKit.dressRoof(site, built.Top, random)
		sign(
			site,
			shed.Name:upper(),
			Vector3.new(0, 22, -site.Depth / 2 - 1.3),
			Vector2.new(36, 5),
			DARK,
			CREAM
		)
		for _, side in { -1, 1 } do
			local x = side * (site.Width / 2 - 10)
			put(site, "Pallet", x, 20, 0)
			put(site, if isDark then "TrashBagB" else "CargoCrate", x, 20, 12, 1)
			put(site, "CeilingLight", side * site.Width / 4, 0, 0, 7.8)
		end
		if not isDark then
			put(site, "Forklift", built.GarageXs[1], 6, 0)
		end
		site.Model:SetAttribute("ReservedFor", shed.ReservedFor)
		WorldSites.finish(site, `IND-P{index}`, "Warehouse", true, parent)
	end
end

--[[
	Builds the port and removes the two landmark blocks it stands in for. Take the
	lots inside the fence away first.
]]
function Module.build(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	landmarks: Instance,
	random: Random,
	parent: Instance
)
	local site = createSite("PortTerminal")
	pave(site, field, network)
	buildQuayWall(site)
	buildYard(site, network, random)
	buildBerth(site, random)

	local into = CFrame.lookAlong(MAIN_GATE, Vector3.xAxis)
	buildGate(site, into, 56, "SOLMARE BAY PORT   TERMINAL 1")
	buildGate(site, CFrame.lookAlong(NORTH_GATE, Vector3.zAxis), 36, "PORT NORTH GATE")
	buildFence(site, getRoadFence(network))
	buildFence(site, {
		NORTH_GATE + Vector3.new(18, 0, 0),
		Vector3.new(EDGE_X - 26, 0, NORTH_GATE.Z),
	})
	buildFence(site, {
		MAIN_GATE + Vector3.new(0, 0, 28),
		Vector3.new(-374, 0, 2592),
		Vector3.new(-374, 0, 2820),
		Vector3.new(-466, 0, 2822),
		Vector3.new(-466, 0, 3006),
		Vector3.new(-232, 0, 3006),
	})
	WorldSites.finish(site, "IND-T1", "PortTerminal", true, parent)
	buildSheds(parent, random)
	buildCranes(landmarks, random)
	buildShip(parent, random)
end

return Module

--!strict

--[[
	The Residential Suburbs. plan lays out house lots along the streets before the
	terrain is written, so the ground can be leveled under each one, and buildAsync
	builds on them afterward.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldHouses = require("./WorldHouses")
const WorldLayout = require("./WorldLayout")
const WorldNeighborhoods = require("./WorldNeighborhoods")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")
const WorldSites = require("./WorldSites")
const WorldStreetscape = require("./WorldStreetscape")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site
export type Rect = { Center: Vector2, Right: Vector2, HalfWidth: number, HalfDepth: number }
type LotSize = { Width: number, Setback: number, Yard: number }
type HouseSize = { Width: number, Depth: number }
type Lot = {
	-- At the middle of the house's floor, facing the street.
	Frame: CFrame,
	Width: number,
	House: HouseSize,
	Setback: number,
	Yard: number,
	Use: string,
	Tier: WorldHouses.Tier,
	Neighborhood: string,
}
export type Plan = { Lots: { Lot }, Streets: { WorldRoads.Road }, Pads: { WorldTerrain.Pad } }

const DISTRICT = "ResidentialSuburbs"
const SEED = 707
const TIERS = {
	Affordable = {
		House = { Width = 34, Depth = 30 },
		Lot = { Width = 52, Setback = 20, Yard = 26 },
		MaxRise = 3,
	},
	Middle = {
		House = { Width = 50, Depth = 34 },
		Lot = { Width = 72, Setback = 26, Yard = 34 },
		MaxRise = 6,
	},
	Luxury = {
		House = { Width = 74, Depth = 44 },
		Lot = { Width = 104, Setback = 38, Yard = 50 },
		MaxRise = 9,
	},
} :: { [WorldHouses.Tier]: { House: HouseSize, Lot: LotSize, MaxRise: number } }

-- Places a neighborhood shares, set beside the road nearest to each point.
const SHARED = {
	{
		Use = "School",
		Name = "Lakeside",
		Near = Vector2.new(-2600, -1540),
		House = { Width = 170, Depth = 60 },
		Lot = { Width = 200, Setback = 30, Yard = 60 },
	},
	{
		Use = "Park",
		Name = "Willow Park",
		Near = Vector2.new(-2595, -1850),
		House = { Width = 130, Depth = 60 },
		Lot = { Width = 134, Setback = 8, Yard = 2 },
	},
	{
		Use = "Park",
		Name = "Beachwood",
		Near = Vector2.new(-1670, -3110),
		House = { Width = 120, Depth = 74 },
		Lot = { Width = 124, Setback = 8, Yard = 2 },
	},
	{
		Use = "Shops",
		Name = "Parkway Corner",
		Near = Vector2.new(-2460, -2200),
		House = { Width = 88, Depth = 44 },
		Lot = { Width = 96, Setback = 34, Yard = 14 },
	},
	{
		Use = "Shops",
		Name = "Beachwood Corner",
		Near = Vector2.new(-1430, -2730),
		House = { Width = 70, Depth = 40 },
		Lot = { Width = 78, Setback = 30, Yard = 10 },
	},
} :: { { Use: string, Name: string, Near: Vector2, House: HouseSize, Lot: LotSize } }

-- Everything past a gate is behind the community's one entrance.
const GATES = {
	{ Road = "HeightsDrive", Name = "Solmare Heights", Near = Vector2.new(-2890, -2925) },
	{ Road = "RidgeCircle", Name = "Ridge Circle", Near = Vector2.new(-2672, -3000) },
}

const FENCE_WOOD = Color3.fromRGB(162, 120, 82)
const WHITE = Color3.fromRGB(242, 240, 234)
const HEDGE = Color3.fromRGB(70, 104, 52)
const DARK_METAL = Color3.fromRGB(52, 56, 60)
const STONE = Color3.fromRGB(206, 196, 178)
const WATER = Color3.fromRGB(64, 178, 206)

local box = WorldArchitecture.box

local function flatten(point: Vector3): Vector2
	return Vector2.new(point.X, point.Z)
end

local function overlaps(a: Rect, b: Rect): boolean
	local offset = b.Center - a.Center
	for _, axis in
		{
			a.Right,
			Vector2.new(-a.Right.Y, a.Right.X),
			b.Right,
			Vector2.new(-b.Right.Y, b.Right.X),
		}
	do
		local reach = 0
		for _, rect in { a, b } do
			local back = Vector2.new(-rect.Right.Y, rect.Right.X)
			reach += math.abs(axis:Dot(rect.Right)) * rect.HalfWidth
			reach += math.abs(axis:Dot(back)) * rect.HalfDepth
		end
		if math.abs(axis:Dot(offset)) >= reach then
			return false
		end
	end
	return true
end

local function getPartRect(part: BasePart, margin: number): Rect
	local right = part.CFrame.RightVector
	return {
		Center = flatten(part.Position),
		Right = Vector2.new(right.X, right.Z).Unit,
		HalfWidth = part.Size.X / 2 + margin,
		HalfDepth = part.Size.Z / 2 + margin,
	}
end

local function isSuburban(point: Vector2): boolean
	local district = WorldLayout.getDistrictAt(point)
	return district ~= nil and district.Name == DISTRICT
end

local function findStreets(network: WorldRoads.Network): { WorldRoads.Road }
	local planned = {} :: { [string]: boolean? }
	for _, street in WorldLayout.NeighborhoodStreets do
		planned[street.Name] = true
	end
	local streets = {}
	for _, road in network.Roads do
		if road.Class ~= "Local" then
			continue
		end
		local inside = 0
		for _, point in road.Points do
			if isSuburban(flatten(point)) then
				inside += 1
			end
		end
		if planned[road.Name] or inside > #road.Points * 0.6 then
			table.insert(streets, road)
		end
	end
	return streets
end

local function findNearestIndex(road: WorldRoads.Road, position: Vector2): number
	local best, nearest = 1, math.huge
	for index, point in road.Points do
		local distance = (flatten(point) - position).Magnitude
		if distance < nearest then
			best, nearest = index, distance
		end
	end
	return best
end

local function getNeighborhood(road: WorldRoads.Road, point: Vector3): (string, WorldHouses.Tier)
	for _, gate in GATES do
		if gate.Road == road.Name then
			local gateIndex = findNearestIndex(road, gate.Near)
			if findNearestIndex(road, flatten(point)) > gateIndex then
				return gate.Name, "Luxury"
			end
			return "Willow Park", "Middle"
		end
	end
	for _, street in WorldLayout.NeighborhoodStreets do
		if street.Name == road.Name then
			local isEastShore = street.Neighborhood == "North Shore" and point.X > -1900
			if street.Neighborhood == "Beachwood" or isEastShore then
				return "Beachwood", "Affordable"
			end
			return street.Neighborhood, "Middle"
		end
	end
	if point.X > -1860 then
		return "Beachwood", "Affordable"
	elseif point.X > -2480 and point.Z > -2060 then
		return "Lakeside", "Affordable"
	end
	return "Parkway Village", "Middle"
end

local Module = {}

--[[
	Chooses the lots. districts holds the plain blocks laid out for every district,
	and nothing outside the suburbs is touched.
]]
function Module.plan(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	districts: Instance,
	parking: Instance
): Plan
	const LOT_GAP = 2
	const STEP = 6 -- studs between road points
	local random = Random.new(SEED)
	local streets = findStreets(network)
	local taken: { Rect } = {}
	local lots: { Lot } = {}
	local pads: { WorldTerrain.Pad } = {}
	local circles = {}

	for _, folder in districts:GetChildren() do
		if folder.Name == DISTRICT then
			continue
		end
		for _, mass in folder:GetChildren() do
			if mass:IsA("BasePart") then
				table.insert(taken, getPartRect(mass, 16))
			end
		end
	end
	for _, lot in parking:GetChildren() do
		local surface = lot:FindFirstChild("Surface")
		if surface and surface:IsA("BasePart") then
			table.insert(taken, getPartRect(surface, 10))
		end
	end
	for _, landmark in WorldLayout.Landmarks do
		table.insert(circles, {
			Center = landmark.Position,
			Radius = Vector2.new(landmark.Size.X, landmark.Size.Z).Magnitude / 2 + 8,
		})
	end
	for _, road in network.Roads do
		if road.CulDeSac then
			table.insert(circles, {
				Center = flatten(road.CulDeSac),
				Radius = WorldRoads.CulDeSacRadius + 4,
			})
		end
	end
	for _, gate in GATES do
		table.insert(circles, { Center = gate.Near, Radius = 62 })
	end

	-- toStreet points from the lot to the road. curb is the outer edge of the
	-- sidewalk in front of the lot's middle.
	local function tryLot(
		curb: Vector3,
		toStreet: Vector2,
		lotSize: LotSize,
		house: HouseSize,
		maxRise: number,
		surface: "Lawn" | "Paving"
	): (CFrame?, string)
		local right = Vector2.new(-toStreet.Y, toStreet.X)
		local fullDepth = lotSize.Setback + house.Depth + lotSize.Yard
		local center = flatten(curb) - toStreet * (fullDepth / 2 + 0.5)
		local rect = {
			Center = center,
			Right = right,
			HalfWidth = lotSize.Width / 2 + LOT_GAP / 2,
			HalfDepth = fullDepth / 2 - 0.5,
		}
		local total = 0
		for x = -1, 1, 0.25 do
			for z = -1, 1, 0.25 do
				local point = center
					+ right * x * rect.HalfWidth
					+ toStreet * z * (rect.HalfDepth - 1)
				local coast = field.GetCoast(point.X, point.Y)
				local height = field.GetHeight(point.X, point.Y)
				if coast < field.GetSandWidth(point.X, point.Y) or height < 8.5 then
					return nil, `low or sandy ground at {point}`
				end
				if WorldRoads.getRoad(network, point) < 0.5 then
					return nil, `a road at {point}`
				end
				for _, circle in circles do
					if (circle.Center - point).Magnitude < circle.Radius then
						return nil, `something reserved at {circle.Center}`
					end
				end
				total += height
			end
		end
		for _, other in taken do
			if overlaps(rect, other) then
				return nil, `another lot at {other.Center}`
			end
		end
		table.insert(taken, rect)

		local natural = total / 81
		local floorY = curb.Y + math.clamp(natural - curb.Y, -4, maxRise) + 0.8
		local middle = flatten(curb) - toStreet * (lotSize.Setback + house.Depth / 2)
		local frame = CFrame.lookAlong(
			Vector3.new(middle.X, floorY, middle.Y),
			Vector3.new(toStreet.X, 0, toStreet.Y)
		)
		const LAWN_DROP = 0.6 -- from the floor to the lawn, and from the curb to its verge
		local curbLevels = {}
		for _, side in { -1, 1 } do
			local corner = flatten(curb) + right * side * lotSize.Width / 2
			local _, _, roadPoint = WorldRoads.getRoad(network, corner)
			local climb = if roadPoint then roadPoint.Y + LAWN_DROP - curb.Y else 0
			table.insert(curbLevels, math.clamp(climb, -8, 8))
		end
		-- Paving is level all the way to the curb, so the ground stays under it.
		local isLawn = surface == "Lawn"
		table.insert(pads, {
			Frame = frame - Vector3.yAxis * LAWN_DROP,
			HalfWidth = lotSize.Width / 2 - 1,
			Back = house.Depth / 2 + lotSize.Yard,
			Front = house.Depth / 2 + 2,
			Curb = house.Depth / 2 + lotSize.Setback,
			CurbLevel = if isLawn then curb.Y - LAWN_DROP - 0.5 else floorY - 1.3,
			CurbSlope = if isLawn then (curbLevels[2] - curbLevels[1]) / lotSize.Width else 0,
		})
		return frame, ""
	end

	for _, place in SHARED do
		local _, direction, roadPoint, road = WorldRoads.getRoad(network, place.Near)
		if not roadPoint or not road then
			error(`{place.Name} {place.Use} has no road near it`)
		end
		local toStreet = Vector2.new(-direction.Y, direction.X)
		if toStreet:Dot(flatten(roadPoint) - place.Near) < 0 then
			toStreet = -toStreet
		end
		-- Back from the curb, because the street may bend along such a wide lot.
		const BEND_ROOM = 7
		local curb = roadPoint
			- Vector3.new(toStreet.X, 0, toStreet.Y) * (road.Half + road.Walk + BEND_ROOM)
			+ Vector3.yAxis * 0.6
		local frame, obstacle = tryLot(
			curb,
			toStreet,
			place.Lot,
			place.House,
			1,
			if place.Use == "Park" then "Lawn" else "Paving"
		)
		if not frame then
			error(`{place.Name} {place.Use} doesn't fit where it was planned: {obstacle}`)
		end
		table.insert(lots, {
			Frame = frame,
			Width = place.Lot.Width,
			House = place.House,
			Setback = place.Lot.Setback,
			Yard = place.Lot.Yard,
			Use = place.Use,
			Tier = "Middle",
			Neighborhood = place.Name,
		})
	end

	local function addHouse(road: WorldRoads.Road, curb: Vector3, toStreet: Vector2, at: Vector3)
		local neighborhood: string, tier: WorldHouses.Tier = getNeighborhood(road, at)
		local spec = TIERS[tier]
		local lotSize = table.clone(spec.Lot)
		lotSize.Setback += random:NextInteger(0, 5)
		local house = {
			Width = spec.House.Width + random:NextInteger(-1, 2) * 2,
			Depth = spec.House.Depth + random:NextInteger(-1, 1) * 2,
		}
		local frame = tryLot(curb, toStreet, lotSize, house, spec.MaxRise, "Lawn")
		-- A smaller yard often still fits where a full one doesn't.
		if not frame then
			lotSize.Yard = 14
			frame = tryLot(curb, toStreet, lotSize, house, spec.MaxRise, "Lawn")
		end
		if not frame then
			return false
		end
		table.insert(lots, {
			Frame = frame,
			Width = lotSize.Width,
			House = house,
			Setback = lotSize.Setback,
			Yard = lotSize.Yard,
			Use = "House",
			Tier = tier,
			Neighborhood = neighborhood,
		})
		return true
	end

	local function lineStreet(road: WorldRoads.Road)
		for _, side in { -1, 1 } do
			local index = 5
			while index < #road.Points - 3 do
				local point = road.Points[index]
				local outward = road.Sides[index] * side
				local curb = point + outward * (road.Half + road.Walk) + Vector3.yAxis * 0.6
				local isInside = road.Class == "Local" or isSuburban(flatten(curb))
				if isInside and addHouse(road, curb, -flatten(outward), point) then
					local _, tier: WorldHouses.Tier = getNeighborhood(road, point)
					index += TIERS[tier].Lot.Width // STEP
				else
					index += 1
				end
			end
		end
		-- More homes around the turning circle.
		local circle = road.CulDeSac
		if circle then
			local along = road.Points[#road.Points] - road.Points[#road.Points - 3]
			for _, angle in { 0, 65, -65, 110, -110 } do
				local outward = CFrame.Angles(0, math.rad(angle), 0)
					* (along * Vector3.new(1, 0, 1)).Unit
				local curb = circle
					+ outward * (WorldRoads.CulDeSacRadius + 5)
					+ Vector3.yAxis * 0.2
				addHouse(road, curb, -flatten(outward), circle)
			end
		end
	end
	for _, road in streets do
		lineStreet(road)
	end
	for _, road in network.Roads do
		if road.Class == "Arterial" then
			lineStreet(road)
		end
	end
	return { Lots = lots, Streets = streets, Pads = pads }
end

-- The site as seen from one spot along its front, where the street may be nearer
-- or lower than it is in the middle.
local function getFrontage(network: WorldRoads.Network, site: Site, x: number): Site
	const MAX_GAP = 90
	local front = table.clone(site)
	for distance = 0, MAX_GAP do
		local point = site.Frame * Vector3.new(x, 0, -site.Depth / 2 - distance)
		local flat = flatten(point)
		local edge, _, roadPoint, road = WorldRoads.getRoad(network, flat)
		if not roadPoint or not road then
			continue
		end
		local circle = road.CulDeSac
		local toCircle = if circle
			then (flatten(circle) - flat).Magnitude - WorldRoads.CulDeSacRadius
			else math.huge
		if circle and toCircle < 0.5 then
			-- There is no sidewalk around a turning circle.
			front.Gap, front.Walk = distance + 0.5, 0
			front.WalkDrop = site.Frame.Y - circle.Y - 0.6
			return front
		elseif edge < 0.5 then
			front.Gap, front.Walk = distance + 0.5, road.Walk
			front.WalkDrop = site.Frame.Y - roadPoint.Y - 0.6
			return front
		end
	end
	return front
end

local function buildFences(site: Site, lot: Lot, y: number)
	local back = site.Depth / 2 + lot.Yard - 2
	local front = site.Depth * 0.1
	local reach = lot.Width / 2 - 1
	local height, thickness, color, material = 5.4, 0.4, FENCE_WOOD, Enum.Material.WoodPlanks
	if lot.Tier == "Luxury" then
		height, thickness, color, material = 6, 2.4, HEDGE, Enum.Material.LeafyGrass
	elseif lot.Tier == "Affordable" then
		height, thickness, color = 3.6, 0.3, WHITE
	end
	-- Reaches a little into the ground, which is only level to within a stud.
	const BURIED = 3.5
	local fullHeight = height + BURIED
	local middleY = y + height / 2 - BURIED / 2
	box(
		site,
		"Fence",
		Vector3.new(0, middleY, back),
		Vector3.new(reach * 2, fullHeight, thickness),
		color,
		material
	)
	for _, side in { -1, 1 } do
		box(
			site,
			"Fence",
			Vector3.new(side * reach, middleY, (front + back) / 2),
			Vector3.new(thickness, fullHeight, back - front),
			color,
			material
		)
		-- Closes the gap to the house, with a gateway left on one side.
		local from = site.Width / 2 + 1
		local gap = if side == 1 then 4.5 else 0
		if reach - from - gap > 1 then
			box(
				site,
				"Fence",
				Vector3.new(side * (from + gap + reach) / 2, middleY, front),
				Vector3.new(reach - from - gap, fullHeight, thickness),
				color,
				material
			)
		end
		if lot.Tier ~= "Luxury" then
			for z = front, back, 9 do
				local post = Vector3.new(side * reach, middleY + 0.3, z)
				box(site, "FencePost", post, Vector3.new(0.7, fullHeight, 0.7), color, material)
			end
		end
	end
end

local function buildPool(site: Site, center: Vector3, size: Vector2)
	const COPING = 1.6
	box(
		site,
		"PoolDeck",
		center - Vector3.yAxis * 0.7,
		Vector3.new(size.X + 12, 2, size.Y + 10),
		STONE,
		Enum.Material.Pavement
	)
	for _, side in { -1, 1 } do
		box(
			site,
			"PoolEdge",
			center + Vector3.new(0, 0.6, side * (size.Y + COPING) / 2),
			Vector3.new(size.X + COPING * 2, 0.8, COPING),
			WHITE
		)
		box(
			site,
			"PoolEdge",
			center + Vector3.new(side * (size.X + COPING) / 2, 0.6, 0),
			Vector3.new(COPING, 0.8, size.Y),
			WHITE
		)
		local lounger = center + Vector3.new(side * size.X * 0.25, 1, size.Y / 2 + 3.4)
		box(site, "Lounger", lounger, Vector3.new(6, 0.5, 2.2), WHITE, Enum.Material.SmoothPlastic)
	end
	local water = box(
		site,
		"PoolWater",
		center + Vector3.yAxis * 0.5,
		Vector3.new(size.X, 0.5, size.Y),
		WATER,
		-- Glass turns solid white where it catches the sun.
		Enum.Material.SmoothPlastic
	)
	water.Transparency = 0.2
	water.CastShadow = false
end

local function buildPlaySet(site: Site, center: Vector3, color: Color3)
	for _, x in { -5, 5 } do
		for _, z in { -2, 2 } do
			local post = center + Vector3.new(x, 3.6, z)
			box(site, "SwingPost", post, Vector3.new(0.5, 8, 0.5), color, Enum.Material.Metal)
		end
	end
	box(site, "SwingBar", center + Vector3.yAxis * 7.6, Vector3.new(11, 0.5, 4.5), color)
	for _, x in { -2, 2 } do
		box(site, "Swing", center + Vector3.new(x, 1.8, 0), Vector3.new(2, 0.3, 1.2), DARK_METAL)
		for _, side in { -0.9, 0.9 } do
			local rope = center + Vector3.new(x + side, 4.6, 0)
			box(site, "SwingRope", rope, Vector3.new(0.12, 5.6, 0.12), DARK_METAL)
		end
	end
end

local function buildYard(site: Site, lot: Lot, y: number, index: number, random: Random)
	const TREES = { "ShadeTree", "SmallShadeTree", "StreetTree", "RoyalPalm" }
	local yard = site.Depth / 2
	local accent = Color3.fromHSV(random:NextNumber(), 0.55, 0.75)
	if lot.Yard >= 26 then
		buildFences(site, lot, y)
		local middle = Vector3.new(0, y, yard + lot.Yard * 0.5)
		if lot.Tier == "Luxury" then
			buildPool(site, middle, Vector2.new(30, 15))
			WorldArchitecture.patioTable(site, middle + Vector3.new(-32, 0, -8), accent)
		elseif index % 4 == 0 and lot.Tier == "Middle" then
			buildPool(site, middle + Vector3.new(-8, 0, 0), Vector2.new(20, 11))
		elseif index % 4 == 1 then
			buildPlaySet(site, middle, accent)
		elseif index % 4 == 2 then
			box(
				site,
				"Patio",
				Vector3.new(0, y - 0.1, yard + 6),
				Vector3.new(18, 0.6, 12),
				STONE,
				Enum.Material.Pavement
			)
			local at = Vector3.new(0, y + 0.2, yard + 6)
			WorldArchitecture.patioTable(site, at, accent)
		else
			local shed = Vector3.new(lot.Width / 2 - 8, y + 3.5, yard + lot.Yard - 8)
			box(site, "Shed", shed, Vector3.new(9, 8, 8), accent, Enum.Material.WoodPlanks)
			box(site, "ShedRoof", shed + Vector3.yAxis * 4.3, Vector3.new(10, 0.6, 9), DARK_METAL)
		end
		local corner = Vector3.new(-lot.Width / 2 + 9, y - 0.2, yard + lot.Yard - 9)
		local tree = TREES[random:NextInteger(1, #TREES)]
		local scale = random:NextNumber(0.8, 1.1)
		WorldPlants.plant(tree, site.Frame * corner, scale, random, site.Model)
	end
	box(
		site,
		"AirConditioner",
		Vector3.new(site.Width / 2 + 2.6, y + 1.6, site.Depth * 0.3),
		Vector3.new(3, 3.4, 3),
		Color3.fromRGB(176, 180, 182),
		Enum.Material.Metal
	)
end

-- Front walk, driveway, mailbox, and front lawn, all following the ground down to
-- the street.
local function buildFront(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	site: Site,
	lot: Lot,
	house: WorldHouses.House,
	number: number,
	random: Random
)
	local doorFront = getFrontage(network, site, house.DoorX)
	WorldArchitecture.frontWalk(
		doorFront,
		house.DoorX,
		5,
		{ Color = Color3.fromRGB(204, 198, 186), Material = Enum.Material.Pavement }
	)
	local driveWidth = if lot.Tier == "Luxury" then 18 elseif lot.Tier == "Middle" then 13 else 10
	local driveFront = getFrontage(network, site, house.GarageX)
	local pavement = if lot.Tier == "Luxury"
		then { Color = Color3.fromRGB(186, 160, 136), Material = Enum.Material.Cobblestone }
		else { Color = Color3.fromRGB(176, 172, 164), Material = Enum.Material.Concrete }
	WorldArchitecture.driveway(driveFront, house.GarageX, driveWidth, pavement)
	if random:NextNumber() < 0.24 and driveFront.Gap > 17 then
		local slope = math.atan(driveFront.WalkDrop / driveFront.Gap)
		local distance = driveFront.Gap * 0.5
		local spot = CFrame.new(
			house.GarageX,
			-driveFront.WalkDrop * 0.5 + 0.1,
			-site.Depth / 2 - distance
		) * CFrame.Angles(-slope, 0, 0)
		WorldProps.car(site.Frame * spot, random, site.Model)
	end

	-- The mailbox stands at the curb by the front walk, with the house number.
	local side = if house.DoorX > house.GarageX then 1 else -1
	local boxX = house.DoorX + side * 5
	local mail = getFrontage(network, site, boxX)
	local foot = Vector3.new(boxX, -mail.WalkDrop, -site.Depth / 2 - mail.Gap + 1.2)
	box(site, "MailPost", foot + Vector3.yAxis * 1.4, Vector3.new(0.4, 4.4, 0.4), WHITE)
	box(site, "MailBox", foot + Vector3.yAxis * 4, Vector3.new(1.2, 1.3, 2.2), DARK_METAL)
	WorldArchitecture.sign(
		site,
		tostring(number),
		foot + Vector3.new(0, 2.9, -0.3),
		Vector2.new(1.8, 0.9),
		WHITE,
		DARK_METAL
	)
	if number % 3 == 0 then
		for offset = 0, 1 do
			local bin = Vector3.new(site.Width / 2 + 2.4, 1.6, -site.Depth * 0.1 - offset * 3)
			local color = if offset == 0 then Color3.fromRGB(44, 84, 62) else DARK_METAL
			box(site, "TrashBin", bin, Vector3.new(2.2, 4.4, 2.4), color)
		end
	end

	const TREES = { "ShadeTree", "StreetTree", "CoconutPalm", "SmallShadeTree", "RoyalPalm" }
	for _, x in { -0.4, 0.4 } do
		local spot = Vector3.new(x * lot.Width, 0, -site.Depth / 2 - lot.Setback * 0.55)
		local isBlocked = math.abs(spot.X - house.GarageX) < driveWidth / 2 + 3
			or math.abs(spot.X - house.DoorX) < 5
		if isBlocked or random:NextNumber() < 0.25 then
			continue
		end
		local world = site.Frame * spot
		local ground = Vector3.new(world.X, field.GetHeight(world.X, world.Z) - 0.2, world.Z)
		local tree = TREES[random:NextInteger(1, #TREES)]
		WorldPlants.plant(tree, ground, random:NextNumber(0.8, 1.15), random, site.Model)
	end
end

local function lineStreets(
	streets: { WorldRoads.Road },
	network: WorldRoads.Network,
	parent: Instance
)
	const SPACING = 9
	local random = Random.new(SEED)
	for _, road in streets do
		local slot = 0
		for index = SPACING, #road.Points - SPACING, SPACING do
			local point = road.Points[index]
			if WorldRoads.getClearance(network, road, point) < 24 + road.Half then
				continue
			end
			slot += 1
			local isByGate = false
			for _, gate in GATES do
				isByGate = isByGate or (gate.Near - flatten(point)).Magnitude < 60
			end
			for _, side in { -1, 1 } do
				local outward = road.Sides[index] * side
				local foot = point + outward * (road.Half + 1.6) + Vector3.yAxis * 0.6
				if not WorldStreetscape.isFree(foot, 3) then
					continue
				end
				if (slot % 2 == 0) == (side == 1) then
					if slot % 4 < 2 then
						WorldStreetscape.buildLamp(foot, -outward, parent)
					elseif slot % 8 == 2 then
						WorldProps.place("Hydrant", CFrame.lookAlong(foot, -outward), parent)
					end
				elseif not isByGate then
					local tree = if random:NextNumber() < 0.7
						then "StreetTree"
						else "SmallShadeTree"
					local scale = random:NextNumber(0.85, 1.1)
					WorldPlants.plant(tree, foot, scale, random, parent)
				end
			end
		end
	end
end

-- Trees over the hillsides and leftover ground that no lot uses.
local function plantWoods(field: WorldTerrain.Field, network: WorldRoads.Network, parent: Instance)
	const TRIES, WANTED = 5200, 420
	const KINDS = { "ShadeTree", "SmallShadeTree", "StreetTree", "Shrub", "CoconutPalm", "Hedge" }
	local random = Random.new(SEED)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { workspace.Terrain }
	overlap.MaxParts = 1
	local planted = 0
	for _ = 1, TRIES do
		if planted >= WANTED then
			break
		end
		local x = random:NextNumber(-3950, -1000)
		local z = random:NextNumber(-3450, -1150)
		local flat = Vector2.new(x, z)
		local height = field.GetHeight(x, z)
		local isDry = height > 8.5 and field.GetCoast(x, z) > field.GetSandWidth(x, z) + 6
		if not isDry or WorldRoads.getRoad(network, flat) < 8 then
			continue
		end
		if not isSuburban(flat) and z > -3000 then
			continue
		end
		local foot = Vector3.new(x, height - 0.4, z)
		local size = Vector3.new(16, 60, 16)
		if #workspace:GetPartBoundsInBox(CFrame.new(foot), size, overlap) > 0 then
			continue
		end
		planted += 1
		local kind = KINDS[random:NextInteger(1, #KINDS)]
		WorldPlants.plant(kind, foot, random:NextNumber(0.8, 1.4), random, parent)
	end
end

--[[
	Replaces the suburbs' plain blocks with the planned homes and shared places.
	Run it after the terrain, roads, and landmarks are built.
]]
function Module.buildAsync(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	districts: Instance,
	landmarks: Instance,
	plan: Plan
)
	local folder = districts:FindFirstChild(DISTRICT)
	if not folder then
		error("The city massing has no Residential Suburbs")
	end
	-- These lots came from the shared layout; the suburbs have their own.
	WorldSites.takeLots(folder, Vector2.zero, 1)

	local random = Random.new(SEED)
	local folders = {} :: { [string]: Folder? }
	local function getFolder(name: string): Folder
		local existing = folders[name]
		if existing then
			return existing
		end
		local created = Instance.new("Folder")
		created.Name = name
		created.Parent = folder
		folders[name] = created
		return created
	end
	local houses, shared = 0, 0
	local lastYield = os.clock()
	for _, lot in plan.Lots do
		local lowest = math.huge
		for _, x in { -0.5, 0, 0.5 } do
			for _, z in { -0.5, 0, 0.5 } do
				local corner = lot.Frame * Vector3.new(x * lot.House.Width, 0, z * lot.House.Depth)
				lowest = math.min(lowest, field.GetHeight(corner.X, corner.Z))
			end
		end
		local model = Instance.new("Model")
		local site: Site = {
			Frame = lot.Frame,
			Width = lot.House.Width,
			Depth = lot.House.Depth,
			Base = lot.Frame.Y - lowest + 2,
			Gap = lot.Setback,
			Walk = 0,
			WalkDrop = 0,
			Model = model,
		}
		local neighborhood = getFolder(lot.Neighborhood)
		if lot.Use == "House" then
			houses += 1
			const LAWN = -0.6 -- the ground, measured from the floor
			local house = WorldHouses.build(site, lot.Tier, houses, random)
			buildYard(site, lot, LAWN, houses, random)
			buildFront(field, network, site, lot, house, 100 + houses, random)
			model.Name = `{100 + houses} {lot.Neighborhood}`
			model:SetAttribute("PropertyId", string.format("RES-%03d", houses))
			model:SetAttribute("PropertyTier", lot.Tier)
			model:SetAttribute("Neighborhood", lot.Neighborhood)
			model:SetAttribute("HouseStyle", house.Style)
			WorldSites.finish(site, string.format("RES-%03d", houses), "House", true, neighborhood)
		else
			shared += 1
			local front = getFrontage(network, site, 0)
			WorldNeighborhoods.buildShared(front, lot.Use, lot.Neighborhood, lot.Yard, random)
			model.Name = `{lot.Neighborhood} {lot.Use}`
			local isReserved = lot.Use ~= "Park"
			WorldSites.finish(site, `RES-P{shared}`, lot.Use, isReserved, neighborhood)
		end
		if os.clock() - lastYield > 0.2 then
			task.wait()
			lastYield = os.clock()
		end
	end

	local entrances = Instance.new("Folder")
	entrances.Name = "Entrances"
	entrances.Parent = folder
	for _, gate in GATES do
		for _, road in plan.Streets do
			if road.Name == gate.Road then
				local index = findNearestIndex(road, gate.Near)
				WorldNeighborhoods.buildGate(field, road, index, gate.Name, entrances)
			end
		end
	end
	WorldNeighborhoods.buildWaterTower(landmarks)

	local streetscape = Instance.new("Folder")
	streetscape.Name = "Streetscape"
	streetscape.Parent = folder
	WorldStreetscape.build(network, DISTRICT, SEED, streetscape, "Arterial")
	lineStreets(plan.Streets, network, streetscape)
	task.wait()
	local woods = Instance.new("Folder")
	woods.Name = "Woods"
	woods.Parent = folder
	plantWoods(field, network, woods)
end

Module.buildPool = buildPool
Module.getFrontage = getFrontage
Module.overlaps = overlaps

return Module

--!strict

--[[
	Fills the open paving between a district's buildings with pocket parks, market
	stalls, and parking courts.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldLayout = require("./WorldLayout")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site
export type ParkCar = (cframe: CFrame, random: Random, parent: Instance) -> ()
export type Kind = {
	Name: string,
	Size: Vector2,
	Build: (site: Site, random: Random, parkCar: ParkCar) -> (),
}

const GRASS = Color3.fromRGB(104, 146, 66)
const CURB = Color3.fromRGB(196, 190, 178)
const ASPHALT = Color3.fromRGB(72, 74, 78)
const WHITE = Color3.fromRGB(240, 238, 232)
const WOOD = Color3.fromRGB(150, 108, 70)

local box = WorldArchitecture.box

local function layPad(site: Site, color: Color3, material: Enum.Material)
	local size = Vector3.new(site.Width, site.Base, site.Depth)
	box(site, "Pad", Vector3.yAxis * -site.Base / 2, size, color, material)
end

local function buildPark(site: Site, random: Random)
	const TREES = { "ShadeTree", "StreetTree", "SmallShadeTree", "ShadeTree" }
	const SHRUBS = { "Shrub", "PinkShrub", "Hedge" }
	local width, depth = site.Width, site.Depth
	layPad(site, CURB, Enum.Material.Pavement)
	for _, side in { -1, 1 } do
		-- A lawn on each side of the path through the middle.
		local lawnWidth = (width - 10) / 2 - 1
		local center = Vector3.new(side * (width / 4 + 2), 0, 0)
		box(
			site,
			"Lawn",
			center + Vector3.yAxis * 0.2,
			Vector3.new(lawnWidth, 0.6, depth - 3),
			GRASS,
			Enum.Material.Grass
		)
		for _, half in { -1, 1 } do
			local tree = TREES[random:NextInteger(1, #TREES)]
			local spot = center + Vector3.new(random:NextNumber(-2, 2), 0.5, half * depth * 0.26)
			local scale = random:NextNumber(0.85, 1.15)
			WorldPlants.plant(tree, site.Frame * spot, scale, random, site.Model)
			local seat = CFrame.new(side * 3.4, 0, half * depth * 0.25)
				* CFrame.Angles(0, side * math.pi / 2, 0)
			WorldProps.place("Bench", site.Frame * seat, site.Model)
		end
		for _ = 1, 5 do
			local shrub = SHRUBS[random:NextInteger(1, #SHRUBS)]
			local spot = center
				+ Vector3.new(
					random:NextNumber(-0.4, 0.4) * lawnWidth,
					0.5,
					random:NextNumber(-0.44, 0.44) * depth
				)
			local scale = random:NextNumber(0.6, 0.9)
			WorldPlants.plant(shrub, site.Frame * spot, scale, random, site.Model)
		end
	end
end

local function buildStalls(site: Site, random: Random)
	const SPACING = 15
	const COLORS = {
		Color3.fromRGB(206, 72, 60),
		Color3.fromRGB(46, 126, 120),
		Color3.fromRGB(226, 160, 58),
		Color3.fromRGB(66, 96, 160),
	}
	const PRODUCE = {
		Color3.fromRGB(220, 60, 44),
		Color3.fromRGB(240, 160, 40),
		Color3.fromRGB(110, 170, 60),
		Color3.fromRGB(236, 212, 80),
	}
	layPad(site, CURB, Enum.Material.Pavement)
	for index = -1, 1 do
		local x = index * SPACING
		local color = COLORS[random:NextInteger(1, #COLORS)]
		for _, side in { -1, 1 } do
			for _, half in { -1, 1 } do
				local post = Vector3.new(x + side * 5, 4.5, 3 + half * 3.5)
				box(site, "StallPost", post, Vector3.new(0.4, 9, 0.4), WOOD, Enum.Material.Wood)
			end
			-- Two slopes make the striped tent roof.
			local slope = box(
				site,
				"StallRoof",
				Vector3.new(x, 9.8, 3 + side * 2.3),
				Vector3.new(12, 0.3, 5.2),
				if side == 1 then WHITE else color
			)
			slope.CFrame *= CFrame.Angles(side * math.rad(22), 0, 0)
			slope.CanCollide = false
		end
		local top = Vector3.new(x, 1.6, 0.6)
		box(site, "StallTable", top, Vector3.new(10, 3.2, 3), color, Enum.Material.WoodPlanks)
		for crate = -1, 1 do
			local spot = Vector3.new(x + crate * 3.1, 3.5, 0.6)
			box(site, "Crate", spot, Vector3.new(2.7, 0.8, 2.4), WOOD, Enum.Material.WoodPlanks)
			local fruit = box(
				site,
				"Produce",
				spot + Vector3.yAxis * 0.5,
				Vector3.new(2.3, 0.6, 2),
				PRODUCE[random:NextInteger(1, #PRODUCE)],
				Enum.Material.Pebble
			)
			fruit.CastShadow = false
		end
	end
	for _, side in { -1, 1 } do
		local spot = CFrame.new(side * (site.Width / 2 - 6), 0, -site.Depth / 2 + 4)
		WorldProps.place("PlanterRound", site.Frame * spot, site.Model)
	end
end

local function buildCourt(site: Site, random: Random, parkCar: ParkCar)
	const STALL, STALL_DEPTH = 11, 20
	layPad(site, ASPHALT, Enum.Material.Asphalt)
	local count = site.Width // STALL
	for index = 0, count do
		local line = box(
			site,
			"ParkingLine",
			Vector3.new((index - count / 2) * STALL, 0.05, site.Depth / 2 - STALL_DEPTH / 2),
			Vector3.new(0.5, 0.1, STALL_DEPTH),
			WHITE
		)
		line.CanCollide = false
		line.CastShadow = false
	end
	for index = 1, count do
		if random:NextNumber() < 0.6 then
			local x = (index - 0.5 - count / 2) * STALL
			local spot = CFrame.new(x, 0, site.Depth / 2 - STALL_DEPTH / 2)
			parkCar(site.Frame * spot, random, site.Model)
		end
	end
end

const KINDS: { Kind } = {
	{ Name = "PocketPark", Size = Vector2.new(46, 40), Build = buildPark },
	{ Name = "MarketStalls", Size = Vector2.new(54, 24), Build = buildStalls },
	{ Name = "PocketPark", Size = Vector2.new(38, 30), Build = buildPark },
	{ Name = "ParkingCourt", Size = Vector2.new(46, 34), Build = buildCourt },
}

local Module = {}

--[[
	Run it last for a district: it only builds where nothing else stands. Set
	AvoidsYards where bare yards lie behind the buildings, to keep off those too, and
	Kinds to put up something other than parks, stalls, and parking.
]]
function Module.build(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	districtName: string,
	seed: number,
	parent: Instance,
	options: { ParkCar: ParkCar?, AvoidsYards: boolean?, Kinds: { Kind }? }?
)
	const STEP = 18
	local avoidsYards = options and options.AvoidsYards
	local parkCar = options and options.ParkCar or WorldProps.car
	local kinds = options and options.Kinds or KINDS
	const MARGIN = 9 -- keeps a way through between a pad and its neighbors
	local random = Random.new(seed)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { workspace.Terrain }
	overlap.MaxParts = 1

	-- The floor height for a pad here, or nil when it doesn't fit.
	local function getFloor(frame: CFrame, size: Vector2): number?
		local lowest, highest = math.huge, -math.huge
		for x = -0.5, 0.5, 0.25 do
			for z = -0.5, 0.5, 0.25 do
				local point = frame * Vector3.new(x * size.X, 0, z * size.Y)
				local flat = Vector2.new(point.X, point.Z)
				local height = field.GetHeight(flat.X, flat.Y)
				lowest, highest = math.min(lowest, height), math.max(highest, height)
				if not WorldLayout.isInDistrict(flat, districtName) then
					return nil
				end
				if WorldRoads.getRoad(network, flat) < 5 then
					return nil
				end
			end
		end
		if highest - lowest > 0.6 then
			return nil
		end
		local space = Vector3.new(size.X + MARGIN * 2, 30, size.Y + MARGIN * 2)
		local above = frame + Vector3.yAxis * (highest + (if avoidsYards then 14.5 else 15.5))
		return if #workspace:GetPartBoundsInBox(above, space, overlap) == 0 then highest else nil
	end

	local center, reach = Vector2.zero, 0
	for _, district in { WorldLayout.BeachDistrict, table.unpack(WorldLayout.Districts) } do
		if district.Name == districtName then
			center, reach = district.Zones[1].Center, district.Zones[1].Radius + 200
		end
	end
	local spots = {}
	for x = -reach, reach, STEP do
		for z = -reach, reach, STEP do
			table.insert(spots, center + Vector2.new(x, z))
		end
	end
	random:Shuffle(spots)

	local built = 0
	for _, spot in spots do
		local kind = kinds[built % #kinds + 1]
		local _, direction, roadPoint = WorldRoads.getRoad(network, spot)
		local facing = Vector3.new(-direction.Y, 0, direction.X)
		local flat = Vector3.new(spot.X, 0, spot.Y)
		if roadPoint and facing:Dot(roadPoint - flat) < 0 then
			facing = -facing
		end
		local frame = CFrame.lookAlong(flat, facing)
		local floor = getFloor(frame, kind.Size)
		if not floor then
			continue
		end
		built += 1
		local model = Instance.new("Model")
		model.Name = kind.Name
		local site: Site = {
			Frame = frame + Vector3.yAxis * (floor + 0.4),
			Width = kind.Size.X,
			Depth = kind.Size.Y,
			Base = 2.4,
			Gap = 0,
			Walk = 0,
			WalkDrop = 0,
			Model = model,
		}
		kind.Build(site, random, parkCar)
		model.Parent = parent
	end
end

return Module

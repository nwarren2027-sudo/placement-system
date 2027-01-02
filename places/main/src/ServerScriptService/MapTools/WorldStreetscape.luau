--!strict

const WorldLayout = require("./WorldLayout")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")

const FURNITURE = {
	"Bench",
	"Hydrant",
	"NewsBlue",
	"PlanterLong",
	"Mailbox",
	"Bench",
	"Bicycle",
	"NewsRed",
	"PlanterRound",
	"BicycleCoral",
}

const WAYS_IN = { Driveway = true, Canopy = true, PierDeck = true } :: { [string]: boolean? }

const WIRE = Color3.fromRGB(46, 48, 52)

local Module = {}

function Module.buildLamp(position: Vector3, toRoad: Vector3, parent: Instance)
	local lamp = WorldProps.place("StreetLight", CFrame.lookAlong(position, toRoad), parent)
	lamp.Name = "StreetLamp"
end
local buildLamp = Module.buildLamp

--[[
	Whether something this wide can stand here without blocking a way in.
]]
function Module.isFree(foot: Vector3, width: number): boolean
	local size = Vector3.new(width, 5, width)
	for _, part in workspace:GetPartBoundsInBox(CFrame.new(foot + Vector3.yAxis * 2), size) do
		if WAYS_IN[part.Name] or part.Name == "Pole" then
			return false
		end
	end
	return true
end
local isFree = Module.isFree

--[[
	Trees, lamps, and street furniture along one district's sidewalks: palms on the
	avenues and in their medians, leafy trees on the side streets. Give a class to
	furnish only its roads. Run it after the
	district's buildings, because it keeps clear of their driveways.
]]
function Module.build(
	network: WorldRoads.Network,
	districtName: string,
	seed: number,
	parent: Instance,
	class: WorldRoads.RoadClass?
)
	const SPACING_STEPS = 6
	const JUNCTION_CLEARANCE = 26
	const BUS_STOP_EVERY = 14
	local random = Random.new(seed)
	local furnitureIndex = 0

	local function isOpen(road: WorldRoads.Road, point: Vector3): boolean
		if not WorldLayout.isInDistrict(Vector2.new(point.X, point.Z), districtName) then
			return false
		end
		if WorldRoads.getClearance(network, road, point) < JUNCTION_CLEARANCE + road.Half then
			return false
		end
		local turnaround = road.CulDeSac
		return not turnaround or (turnaround - point).Magnitude >= 50
	end

	local function plantRow(road: WorldRoads.Road, index: number, slot: number)
		local point = road.Points[index]
		if road.Class == "Arterial" then
			const SHRUBS = { "Shrub", "PinkShrub", "Hedge" }
			for _, offset in { -2, 2 } do
				local bed = road.Points[index + offset] + Vector3.yAxis * 0.7
				local shrub = SHRUBS[random:NextInteger(1, #SHRUBS)]
				WorldPlants.plant(shrub, bed, random:NextNumber(0.6, 0.8), random, parent)
			end
			if slot % 2 == 0 then
				WorldPlants.palm(point + Vector3.yAxis * 0.7, random, parent)
				return
			end
		end
		for _, side in { -1, 1 } do
			local outward = road.Sides[index] * side
			local foot = point + outward * (road.Half + 1.6) + Vector3.yAxis * 0.6
			if not isFree(foot, 3) then
				continue
			end
			-- Lamps and trees swap sides each time.
			if (slot // 2 % 2 == 0) == (side == 1) then
				buildLamp(foot, -outward, parent)
			elseif road.Class == "Arterial" then
				WorldPlants.palm(foot, random, parent)
			else
				local scale = random:NextNumber(0.9, 1.15)
				local tree = if random:NextNumber() < 0.6 then "StreetTree" else "SmallShadeTree"
				WorldPlants.plant(tree, foot, scale, random, parent)
			end
		end
	end

	-- Halfway between the trees and lamps.
	local function furnish(road: WorldRoads.Road, index: number)
		local point = road.Points[index]
		for _, side in { -1, 1 } do
			local outward = road.Sides[index] * side
			furnitureIndex += 1
			if road.Class == "Arterial" and furnitureIndex % BUS_STOP_EVERY == 0 then
				local foot = point + outward * (road.Half + 5.6) + Vector3.yAxis * 0.6
				if isFree(foot, 24) then
					WorldProps.place("BusStop", CFrame.lookAlong(foot, -outward), parent)
				end
				continue
			end
			local foot = point + outward * (road.Half + 2.2) + Vector3.yAxis * 0.6
			if isFree(foot, 9) then
				local name = FURNITURE[furnitureIndex % #FURNITURE + 1]
				-- The round planter only fits on the avenues' wider sidewalks.
				if name == "PlanterRound" and road.Class ~= "Arterial" then
					name = "PlanterLong"
				end
				if name == "PlanterRound" then
					foot += outward * 3
				end
				-- Bicycles are long front to back, so they stand along the curb.
				local isBicycle = name:find("^Bicycle") ~= nil
				local turn = CFrame.Angles(0, if isBicycle then math.pi / 2 else 0, 0)
				WorldProps.place(name, CFrame.lookAlong(foot, outward) * turn, parent)
			end
		end
	end

	for _, road in network.Roads do
		local isStreet = road.Class == "Arterial" or road.Class == "Local"
		if not isStreet or (class and road.Class ~= class) then
			continue
		end
		local slot = 0
		for index = SPACING_STEPS, #road.Points - SPACING_STEPS, SPACING_STEPS do
			if isOpen(road, road.Points[index]) then
				slot += 1
				plantRow(road, index, slot)
			end
			local between = index + SPACING_STEPS // 2
			if isOpen(road, road.Points[between]) then
				furnish(road, between)
			end
		end
	end
end

function Module.isEmpty(center: Vector3, size: Vector3): boolean
	local overlap = OverlapParams.new()
	overlap.FilterDescendantsInstances = { workspace.Terrain }
	return #workspace:GetPartBoundsInBox(CFrame.new(center), size, overlap) == 0
end
local isEmpty = Module.isEmpty

local function isInDistrict(point: Vector3, districtName: string): boolean
	return WorldLayout.isInDistrict(Vector2.new(point.X, point.Z), districtName)
end

local function strungWire(from: Model, to: Model)
	const HEIGHT, SAG = 31, 3
	local ends = {}
	for index, pole in { from, to } do
		local part = pole:FindFirstChildWhichIsA("BasePart", true) :: BasePart
		local attachment = Instance.new("Attachment")
		attachment.Parent = part
		attachment.WorldCFrame = CFrame.new(pole:GetPivot().Position + Vector3.yAxis * HEIGHT)
			* CFrame.Angles(0, 0, if index == 1 then -math.pi / 2 else math.pi / 2)
		ends[index] = attachment
	end
	local wire = Instance.new("Beam")
	wire.Name = "Wire"
	wire.Attachment0, wire.Attachment1 = ends[1], ends[2]
	wire.CurveSize0, wire.CurveSize1 = SAG, -SAG
	wire.Width0, wire.Width1 = 0.16, 0.16
	wire.FaceCamera = true
	wire.Segments = 8
	wire.Color = ColorSequence.new(WIRE)
	wire.LightInfluence = 1
	wire.Transparency = NumberSequence.new(0)
	wire.Parent = from
end

--[[
	Wooden poles and wires down one side of the back streets, and out of driveways by
	the given clearance.
]]
function Module.buildPowerLines(
	network: WorldRoads.Network,
	districtName: string,
	parent: Instance,
	drivewayClearance: number?
)
	const SPACING, LONGEST_WIRE = 8, 170
	for _, road in network.Roads do
		if road.Class ~= "Local" then
			continue
		end
		local last: Model? = nil
		for index = SPACING, #road.Points - SPACING, SPACING do
			local point = road.Points[index]
			local outward = road.Sides[index]
			local foot = point + outward * (road.Half + road.Walk - 0.8) + Vector3.yAxis * 0.6
			if
				not isInDistrict(point, districtName)
				or WorldRoads.getClearance(network, road, foot) < 12
				or (drivewayClearance and not isFree(foot, drivewayClearance))
				or not isEmpty(foot + Vector3.yAxis * 4, Vector3.new(3, 6, 3))
				or not isEmpty(foot + Vector3.yAxis * 31, Vector3.new(14, 6, 14))
			then
				continue
			end
			local pole = WorldProps.place(
				"TelephonePole",
				CFrame.lookAlong(foot, outward:Cross(Vector3.yAxis)),
				parent
			)
			if last and (last:GetPivot().Position - foot).Magnitude < LONGEST_WIRE then
				strungWire(last, pole)
			end
			last = pole
		end
	end
end

--[[
	Takes out the trees, lamps, and poles that stand under a raised highway and are tall
	enough to come up through it. Run it after every district is furnished. Returns how
	many it removed.
]]
function Module.clearHighways(root: Instance): number
	const RAISED_Y = 20
	local decks = {}
	for _, part in (root :: any).Transport:GetDescendants() do
		if part:IsA("BasePart") and part.Name == "Road" and part.Position.Y > RAISED_Y then
			table.insert(decks, part)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = decks
	local removed = 0
	for _, folder in (root :: any).Districts:GetDescendants() do
		if folder.Name ~= "Streetscape" and folder.Name ~= "PowerLines" then
			continue
		end
		for _, model in folder:GetChildren() do
			if not model:IsA("Model") then
				continue
			end
			local foot = model:GetPivot().Position
			local frame, size = model:GetBoundingBox()
			local height = frame.Position.Y + size.Y / 2 - foot.Y
			if workspace:Raycast(foot, Vector3.yAxis * height, params) then
				model:Destroy()
				removed += 1
			end
		end
	end
	return removed
end

return Module

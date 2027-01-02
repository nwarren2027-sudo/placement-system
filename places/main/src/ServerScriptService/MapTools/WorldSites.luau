--!strict

--[[
	Turns the city's plain blocks into building sites, for the district modules.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldRoads = require("./WorldRoads")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site
export type Lot = { Position: Vector3, Size: Vector3, Closeness: number }

local Module = {}

--[[
	Sets a site down on its lot, level with the sidewalk, with its front to the
	road. facing points from the building to the street.
]]
function Module.createSite(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	position: Vector2,
	size: Vector3,
	facing: Vector3,
	name: string,
	maxGap: number
): Site
	local front = Vector2.new(facing.X, facing.Z)
	local right = Vector2.new(-front.Y, front.X)
	local lowest, highest = math.huge, -math.huge
	for x = -0.5, 0.5, 0.25 do
		for z = -0.5, 0.5, 0.25 do
			local corner = position + right * x * size.X + front * z * size.Z
			local height = field.GetHeight(corner.X, corner.Y)
			lowest, highest = math.min(lowest, height), math.max(highest, height)
		end
	end
	-- Walks out from the front wall until it meets a sidewalk.
	local gap, walkY, walk = 0, highest, 0
	for distance = 0, maxGap do
		local point = position + front * (size.Z / 2 + distance)
		local edge, _, roadPoint, road = WorldRoads.getRoad(network, point)
		if edge < 0.5 and roadPoint and road then
			-- Ramps and the expressway have no driveways or front doors on them.
			if road.Class == "Arterial" or road.Class == "Local" then
				gap, walkY, walk = distance + 1, roadPoint.Y + 0.6, road.Walk
			end
			break
		end
	end
	local floorY = math.max(highest + 0.4, walkY)
	local model = Instance.new("Model")
	model.Name = name
	return {
		Frame = CFrame.lookAlong(Vector3.new(position.X, floorY, position.Y), facing),
		Width = size.X,
		Depth = size.Z,
		Base = floorY - lowest + 2,
		Gap = gap,
		Walk = walk,
		WalkDrop = floorY - walkY,
		Model = model,
	}
end

local createSite = Module.createSite

-- Keeps the footprint, and faces whichever side has the nearest street.
local function findStreetSide(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	position: Vector2,
	size: Vector3,
	facing: Vector3,
	name: string,
	maxGap: number
): Site?
	local best: Site? = nil
	for turn = 0, 3 do
		local side = CFrame.Angles(0, turn * math.pi / 2, 0) * facing
		local turned = if turn % 2 == 0 then size else Vector3.new(size.Z, size.Y, size.X)
		local choice = createSite(field, network, position, turned, side, name, maxGap)
		if choice.Gap > 0 and (not best or choice.Gap < best.Gap) then
			best = choice
		end
	end
	return best
end

--[[
	Takes a district's blocks away and returns their lots, nearest the center first.
	Closeness runs from 1 at the center to 0 at reach studs away.
]]
function Module.takeLots(folder: Instance, center: Vector2, reach: number): { Lot }
	local lots = {}
	for _, mass in folder:GetChildren() do
		if mass:IsA("BasePart") and mass.Name == "BuildingMass" then
			local distance = (Vector2.new(mass.Position.X, mass.Position.Z) - center).Magnitude
			table.insert(lots, {
				Position = mass.Position,
				Size = mass.Size,
				Closeness = math.clamp(1 - distance / reach, 0, 1),
			})
			mass:Destroy()
		end
	end
	table.sort(lots, function(a, b)
		return a.Closeness > b.Closeness
	end)
	return lots
end

--[[
	A lot's site, facing the nearest street. A lot with no street close by gets no
	way in, unless farGap lets it reach for one this many studs away.
]]
function Module.createLotSite(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	lot: Lot,
	name: string,
	farGap: number?
): Site
	const MAX_GAP = 90
	local position = Vector2.new(lot.Position.X, lot.Position.Z)
	local _, direction, roadPoint = WorldRoads.getRoad(network, position)
	local facing = Vector3.new(-direction.Y, 0, direction.X)
	if roadPoint and facing:Dot(roadPoint - lot.Position) < 0 then
		facing = -facing
	end
	-- The lot's long side runs along the road, which is the block's Z.
	local size = Vector3.new(lot.Size.Z, lot.Size.Y, lot.Size.X)
	local first = createSite(field, network, position, size, facing, name, MAX_GAP)
	if first.Gap > 0 then
		return first
	end
	return findStreetSide(field, network, position, size, facing, name, MAX_GAP)
		or (farGap and findStreetSide(field, network, position, size, facing, name, farGap))
		or first
end

function Module.finish(site: Site, id: string, use: string, isReserved: boolean, parent: Instance)
	site.Model:SetAttribute("BuildingId", id)
	site.Model:SetAttribute("BuildingUse", use)
	site.Model:SetAttribute("InteriorReserved", isReserved)
	site.Model.Parent = parent
end

--[[
	Swaps a landmark's plain block for a site of the same footprint that faces the
	nearest street. Returns the site and the block's height.
]]
function Module.takeLandmark(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	landmarks: Instance,
	name: string
): (Site, number)
	const MAX_GAP = 180
	local block = landmarks:FindFirstChild(name)
	if not block or not block:IsA("BasePart") then
		error(`Landmarks has no block named {name}`)
	end
	local position = Vector2.new(block.Position.X, block.Position.Z)
	local size = block.Size
	block:Destroy()
	local facing = Vector3.zAxis
	local site = findStreetSide(field, network, position, size, facing, name, MAX_GAP)
	if not site then
		error(`{name} has no street near it`)
	end
	return site, size.Y
end

return Module

--!strict
--!native

const WorldLayout = require("./WorldLayout")
const WorldTerrain = require("./WorldTerrain")

const STEP = 6
const INDEX_CELL = 64
const GROUND_TOP = WorldLayout.LandY + 1
const HIGHWAY_TOP = WorldLayout.HighwayDeckY
const HIGHWAY_DESCENT = 460
const RAMP_LENGTH = 520
const RAMP_REACH = 110
-- Roads this far apart in height pass over each other.
const LEVEL_GAP = 12

const LOCAL_STEP = 12
const LOCAL_MAX_LENGTH = 1100
const LOCAL_MIN_LENGTH = 170
const LOCAL_MAX_GRADE = 0.13

const ASPHALT = Color3.fromRGB(72, 73, 78)
const HIGHWAY_ASPHALT = Color3.fromRGB(58, 59, 64)
const SIDEWALK = Color3.fromRGB(188, 184, 175)
const CONCRETE = Color3.fromRGB(170, 168, 162)
const MEDIAN = Color3.fromRGB(98, 140, 64)
const WHITE = Color3.fromRGB(235, 235, 230)
const YELLOW = Color3.fromRGB(240, 190, 50)

export type RoadClass = "Highway" | "Arterial" | "Local" | "Ramp" | "Bridge"
export type Road = {
	Name: string,
	Class: RoadClass,
	Half: number,
	Walk: number,
	Points: { Vector3 },
	Sides: { Vector3 },
	HasParking: boolean,
	CulDeSac: Vector3?,
	Bridge: WorldLayout.BridgeDesign?,
}
type Entry = { Road: Road, Index: number }
type Hit = { Edge: number, Road: Road, Point: Vector3, Direction: Vector2 }
export type Network = {
	Roads: { Road },
	Cells: { [number]: { Entry }? },
	Junctions: { Vector2 },
}

local Module = {}

Module.CulDeSacRadius = 30

local function flatten(point: Vector3): Vector2
	return Vector2.new(point.X, point.Z)
end

local function getSides(points: { Vector3 }): { Vector3 }
	local sides = {}
	for index in points do
		local before = points[math.max(index - 1, 1)]
		local after = points[math.min(index + 1, #points)]
		local along = flatten(after - before).Unit
		sides[index] = Vector3.new(-along.Y, 0, along.X)
	end
	return sides
end

local function resample(points: { Vector2 }): { Vector2 }
	local length = 0
	for index = 1, #points - 1 do
		length += (points[index + 1] - points[index]).Magnitude
	end
	local count = math.max(math.round(length / STEP), 1)
	local step = length / count
	local result = { points[1] }
	local travelled, target = 0, step
	for index = 1, #points - 1 do
		local from, to = points[index], points[index + 1]
		local span = (to - from).Magnitude
		while target <= travelled + span and #result < count do
			table.insert(result, from:Lerp(to, (target - travelled) / span))
			target += step
		end
		travelled += span
	end
	table.insert(result, points[#points])
	return result
end

local function getCellKey(cellX: number, cellZ: number): number
	return cellX * 4096 + cellZ
end

local function addRoad(network: Network, road: Road)
	table.insert(network.Roads, road)
	for index, point in road.Points do
		local key = getCellKey(point.X // INDEX_CELL, point.Z // INDEX_CELL)
		local cell = network.Cells[key]
		if not cell then
			cell = {}
			network.Cells[key] = cell
		end
		table.insert(cell :: { Entry }, { Road = road, Index = index })
	end
end

local function createRoad(
	name: string,
	class: RoadClass,
	points: { Vector3 },
	bridge: WorldLayout.BridgeDesign?
): Road
	return {
		Name = name,
		Class = class,
		Half = (if bridge then bridge.RoadWidth else WorldLayout.RoadWidths[class]) / 2,
		Walk = if bridge then bridge.WalkWidth else WorldLayout.SidewalkWidths[class],
		Bridge = bridge,
		Points = points,
		Sides = getSides(points),
		HasParking = false,
	}
end

--[[
	Finds the road whose edge is nearest to a point, up to reach studs away. Edge
	is negative on the road itself. accept filters which roads count.
]]
local function findNearest(
	network: Network,
	position: Vector2,
	reach: number,
	accept: ((road: Road, index: number) -> boolean)?
): Hit?
	local cellReach = math.ceil(reach / INDEX_CELL)
	local cellX, cellZ = position.X // INDEX_CELL, position.Y // INDEX_CELL
	local best: Hit? = nil
	local bestEdge = math.huge
	for x = cellX - cellReach, cellX + cellReach do
		for z = cellZ - cellReach, cellZ + cellReach do
			local cell = network.Cells[getCellKey(x, z)]
			if not cell then
				continue
			end
			for _, entry in cell do
				local road = entry.Road
				if accept and not accept(road, entry.Index) then
					continue
				end
				local from = road.Points[entry.Index]
				local to = road.Points[entry.Index + 1] or from
				local along = to - from
				local offset = Vector3.new(position.X - from.X, 0, position.Y - from.Z)
				local flatSquared = along.X * along.X + along.Z * along.Z
				local t = if flatSquared > 0
					then math.clamp((offset.X * along.X + offset.Z * along.Z) / flatSquared, 0, 1)
					else 0
				local point = from + along * t
				local edge = (Vector2.new(point.X, point.Z) - position).Magnitude - road.Half
				if edge < bestEdge then
					local side = road.Sides[entry.Index]
					bestEdge = edge
					best = {
						Edge = edge,
						Road = road,
						Point = point,
						Direction = Vector2.new(side.Z, -side.X),
					}
				end
			end
		end
	end
	return best
end

local function isOnGround(road: Road, index: number): boolean
	return road.Class ~= "Highway" or road.Points[index].Y < GROUND_TOP + LEVEL_GAP
end

--[[
	Returns the distance from a point to the outside of the nearest ground-level
	road, sidewalk included, that road's direction, its nearest point, and the road.
]]
function Module.getRoad(network: Network, position: Vector2): (number, Vector2, Vector3?, Road?)
	local hit = findNearest(network, position, 128)
	if not hit then
		return math.huge, Vector2.xAxis, nil, nil
	end
	return hit.Edge - hit.Road.Walk, hit.Direction, hit.Point, hit.Road
end

local function getNearestJunction(network: Network, position: Vector2): (Vector2?, number)
	local nearest, nearestDistance = nil :: Vector2?, math.huge
	for _, junction in network.Junctions do
		local distance = (junction - position).Magnitude
		if distance < nearestDistance then
			nearest, nearestDistance = junction, distance
		end
	end
	return nearest, nearestDistance
end

local function addJunction(network: Network, position: Vector2)
	local _, distance = getNearestJunction(network, position)
	if distance > 30 then
		table.insert(network.Junctions, position)
	end
end

local function addMainRoads(network: Network)
	for index, route in WorldLayout.Routes do
		if route.Class ~= "Highway" and route.Class ~= "Arterial" then
			continue
		end
		local flat = resample(WorldLayout.smoothPoints(route.Points, false))
		local isHighway = route.Class == "Highway"
		local points = {}
		for pointIndex, point in flat do
			-- Small height differences stop overlapping surfaces flickering.
			local y = GROUND_TOP + 0.06 + index % 6 * 0.012
			if isHighway then
				local climb = math.clamp((pointIndex - 1) * STEP / HIGHWAY_DESCENT, 0, 1)
				y = GROUND_TOP + 0.15 + (HIGHWAY_TOP - GROUND_TOP - 0.15) * climb
			end
			points[pointIndex] = Vector3.new(point.X, y, point.Y)
		end
		addRoad(
			network,
			createRoad(route.Name, if isHighway then "Highway" else "Arterial", points)
		)
	end

	for _, road in network.Roads do
		if road.Class ~= "Arterial" then
			continue
		end
		local wasCrossing = false
		for index, point in road.Points do
			local hit = findNearest(network, flatten(point), 40, function(other, otherIndex)
				return other ~= road and other.Class == "Arterial" and isOnGround(other, otherIndex)
			end)
			local isCrossing = hit ~= nil and hit.Edge < 4 - hit.Road.Half
			if isCrossing and not wasCrossing then
				addJunction(network, flatten(point))
			end
			wasCrossing = isCrossing
			if index == 1 or index == #road.Points then
				addJunction(network, flatten(point))
			end
		end
	end
end

local function smoothstep(low: number, high: number, value: number): number
	local t = math.clamp((value - low) / (high - low), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Rises from 0 to 1 at a steady slope, rounded off at the foot and the crest.
local function getRampCurve(progress: number, rounding: number): number
	local t = math.clamp(progress, 0, 1)
	local slope = 1 / (1 - rounding)
	if t < rounding then
		return slope * t * t / (2 * rounding)
	elseif t > 1 - rounding then
		return 1 - slope * (1 - t) ^ 2 / (2 * rounding)
	end
	return slope * (t - rounding / 2)
end

local function addBridges(network: Network, field: WorldTerrain.Field)
	const ROUNDING = 120
	for _, route in WorldLayout.Routes do
		local design = route.Bridge
		if not design then
			continue
		end
		local flat = resample(route.Points)
		local first, last = flat[1], flat[#flat]
		local startHit = findNearest(network, first, 32)
		local endHit = findNearest(network, last, 32)
		-- Sits just under the road it meets, so the overlap does not flicker.
		local startY = if startHit
			then startHit.Point.Y - 0.02
			else field.GetHeight(first.X, first.Y) + 1
		local endY = if endHit then endHit.Point.Y - 0.02 else field.GetHeight(last.X, last.Y) + 1
		local length = (last - first).Magnitude
		local rounding = ROUNDING / design.RampLength
		local points = {}
		for index, point in flat do
			local fromStart = (point - first).Magnitude
			local isFirstHalf = fromStart < length / 2
			local distance = if isFirstHalf then fromStart else length - fromStart
			local footY = if isFirstHalf then startY else endY
			local climb = getRampCurve(distance / design.RampLength, rounding)
			points[index] = Vector3.new(point.X, footY + (design.DeckY - footY) * climb, point.Y)
		end
		local bridge = createRoad(route.Name, "Bridge", points, design)
		if not endHit then
			bridge.CulDeSac = points[#points]
		end
		addRoad(network, bridge)
	end
end

local function findRoad(network: Network, name: string): Road
	for _, road in network.Roads do
		if road.Name == name then
			return road
		end
	end
	error(`WorldLayout has no road named {name}`)
end

local function addRamps(network: Network)
	local highway = findRoad(network, "BayExpressway")
	const FULL_HEIGHT_FROM = 335
	const GROUND_FROM = 25
	for _, interchange in WorldLayout.Interchanges do
		local arterial = findRoad(network, interchange.Road)
		local crossing, crossingDistance = 1, math.huge
		for index, point in highway.Points do
			local distance = (flatten(point) - interchange.Near).Magnitude
			if distance < crossingDistance then
				crossing, crossingDistance = index, distance
			end
		end

		for _, way in { -1, 1 } do
			for _, side in { -1, 1 } do
				local foot =
					flatten(highway.Points[crossing] + highway.Sides[crossing] * side * RAMP_REACH)
				local landing = findNearest(network, foot, 128, function(road)
					return road == arterial
				end)
				if not landing then
					continue
				end
				local function getHighwayIndex(distance: number): number
					local index = crossing + way * math.round(distance / STEP)
					return math.clamp(index, 1, #highway.Points)
				end

				local points = {}
				local descentStart = 1
				local landingPoint =
					Vector3.new(landing.Point.X, GROUND_TOP + 0.13, landing.Point.Z)
				for distance = RAMP_LENGTH, 0, -STEP do
					local index = getHighwayIndex(distance)
					local lateral = RAMP_REACH
						- (RAMP_REACH - 27) * smoothstep(0, RAMP_LENGTH, distance)
					local base = highway.Points[index] + highway.Sides[index] * side * lateral
					local point = base + Vector3.yAxis * 0.05
					-- The last stretch bends to meet the arterial where it really is.
					local bend = 1 - smoothstep(0, 90, distance)
					point = point:Lerp(Vector3.new(landingPoint.X, point.Y, landingPoint.Z), bend)
					local last = points[#points]
					if not last or flatten(point - last).Magnitude > 1.5 then
						table.insert(points, point)
						if distance >= FULL_HEIGHT_FROM then
							descentStart = #points
						end
					end
				end

				-- Inside a tight highway bend the offset path kinks back on itself.
				for _ = 1, 16 do
					local before = points[1]
					for index = 2, #points - 1 do
						local point = points[index]
						points[index] = point:Lerp((before + points[index + 1]) / 2, 0.5)
						before = point
					end
				end

				-- Measured along the ramp, since the inside of a bend is shorter.
				local lengths = { [descentStart] = 0 }
				for index = descentStart + 1, #points do
					local span = flatten(points[index] - points[index - 1]).Magnitude
					lengths[index] = lengths[index - 1] + span
				end
				local descent = lengths[#points] - GROUND_FROM
				local startY = points[descentStart].Y
				for index = descentStart, #points do
					local fall = math.min(lengths[index] / descent, 1)
					local y = startY + (landingPoint.Y - startY) * fall
					points[index] = Vector3.new(points[index].X, y, points[index].Z)
				end
				local name = `{interchange.Road}Ramp{if way < 0 then "North" else "South"}{if side
						< 0
					then "A"
					else "B"}`
				addRoad(network, createRoad(name, "Ramp", points))
				addJunction(network, flatten(landingPoint))
			end
		end
	end
end

local function isBuildable(
	network: Network,
	field: WorldTerrain.Field,
	position: Vector2,
	previous: Vector2
): boolean
	if field.GetCoast(position.X, position.Y) < field.GetSandWidth(position.X, position.Y) + 60 then
		return false
	end
	if field.GetHeight(position.X, position.Y) < 8 or field.IsMarsh(position.X, position.Y) then
		return false
	end
	local grade =
		math.abs(field.GetGrade(position.X, position.Y) - field.GetGrade(previous.X, previous.Y))
	if grade / LOCAL_STEP > LOCAL_MAX_GRADE then
		return false
	end
	if (position - WorldLayout.SpawnPosition).Magnitude < 70 then
		return false
	end
	for _, landmark in WorldLayout.Landmarks do
		local reach = Vector2.new(landmark.Size.X, landmark.Size.Z).Magnitude / 2 + 30
		if (position - landmark.Position).Magnitude < reach then
			return false
		end
	end
	local ramp = findNearest(network, position, 64, function(road)
		return road.Class == "Ramp" or road.Class == "Bridge"
	end)
	return not ramp or ramp.Edge > 34
end

-- Follows a gently wandering line from a road until it meets another road.
local function traceLocal(
	network: Network,
	field: WorldTerrain.Field,
	origin: Road,
	start: Vector2,
	heading: Vector2
): ({ Vector2 }?, boolean)
	local points = { start }
	local position = start
	local direction = heading
	local joined = false
	local function counts(road: Road): boolean
		if road.Class ~= "Arterial" and road.Class ~= "Local" then
			return false
		end
		return road ~= origin or #points * LOCAL_STEP > origin.Half + 90
	end

	while #points * LOCAL_STEP < LOCAL_MAX_LENGTH do
		local turn = math.noise(position.X / 260, position.Y / 260, 31) * 0.07
		direction = Vector2.new(
			direction.X * math.cos(turn) - direction.Y * math.sin(turn),
			direction.X * math.sin(turn) + direction.Y * math.cos(turn)
		)
		local following = position + direction * LOCAL_STEP
		local hit = findNearest(network, following, 128, counts)
		if hit and hit.Edge < 6 then
			local target = flatten(hit.Point)
			local junction, distance = getNearestJunction(network, target)
			if junction and distance < 45 then
				target = junction
			elseif distance < 85 then
				break
			end
			if math.abs(hit.Direction:Dot(direction)) < 0.72 and #points > 5 then
				table.insert(points, target)
				joined = true
			end
			break
		end
		if hit and hit.Edge < 135 and math.abs(hit.Direction:Dot(direction)) > 0.8 then
			break
		end
		if not isBuildable(network, field, following, position) then
			break
		end
		position = following
		table.insert(points, position)
	end

	if not joined then
		-- Step back until the turning circle at the end has room.
		while #points * LOCAL_STEP > LOCAL_MIN_LENGTH do
			local hit = findNearest(network, points[#points], 128, counts)
			if not hit or hit.Edge > Module.CulDeSacRadius + 34 then
				break
			end
			table.remove(points)
		end
	end
	if #points * LOCAL_STEP < (if joined then 90 else LOCAL_MIN_LENGTH) then
		return nil, false
	end
	return points, joined
end

-- Junctions and turning circles are flat, so a street holds one height next to
-- them and eases to its own height farther on.
local function levelEnd(points: { Vector3 }, isStart: boolean, endY: number, heldPoints: number)
	const EASE_POINTS = 18
	local easePoints = math.clamp(#points // 2 - heldPoints, 1, EASE_POINTS)
	for offset = 0, heldPoints + easePoints - 1 do
		local index = if isStart then 1 + offset else #points - offset
		local point = points[index]
		local ease = 1 - math.max(offset - heldPoints, 0) / easePoints
		points[index] = Vector3.new(point.X, point.Y + (endY - point.Y) * ease, point.Z)
	end
end

local function addLocalStreets(network: Network, field: WorldTerrain.Field)
	const PASSES = 3
	local firstRoad = 1
	for _ = 1, PASSES do
		local lastRoad = #network.Roads
		for roadIndex = firstRoad, lastRoad do
			local road = network.Roads[roadIndex]
			local canBranch = road.Class == "Arterial" or road.Class == "Local"
			if not canBranch or road.Points[1].X > 0 then
				continue
			end
			local sinceLast = 1e4
			for index = 12, #road.Points - 12 do
				sinceLast += STEP
				local start = flatten(road.Points[index])
				local district = WorldLayout.getDistrictAt(start)
				if not district or sinceLast < district.StreetSpacing then
					continue
				end
				local _, junctionDistance = getNearestJunction(network, start)
				if junctionDistance < 150 then
					continue
				end
				local side = road.Sides[index]
				local didAdd = false
				for _, sign in { -1, 1 } do
					local heading = Vector2.new(side.X, side.Z) * sign
					local line, joined = traceLocal(network, field, road, start, heading)
					if not line then
						continue
					end
					local points = {}
					local lift = 1 + #network.Roads % 5 * 0.01
					for _, point in resample(line) do
						local y = field.GetGrade(point.X, point.Y) + lift
						table.insert(points, Vector3.new(point.X, y, point.Y))
					end
					const JUNCTION_POINTS = 5
					const TURNAROUND_POINTS = 7
					levelEnd(points, true, road.Points[index].Y - 0.02, JUNCTION_POINTS)
					local last = points[#points]
					local hit = if joined
						then findNearest(network, flatten(last), 64, function(other)
							return other.Class == "Arterial" or other.Class == "Local"
						end)
						else nil
					if hit then
						levelEnd(points, false, hit.Point.Y - 0.02, JUNCTION_POINTS)
					else
						levelEnd(points, false, last.Y, TURNAROUND_POINTS)
					end
					local street = createRoad(`Street{#network.Roads}`, "Local", points)
					street.HasParking = district.HasStreetParking
					if joined then
						addJunction(network, line[#line])
					else
						street.CulDeSac = points[#points]
					end
					addRoad(network, street)
					didAdd = true
				end
				if didAdd then
					addJunction(network, start)
					sinceLast = 0
				end
			end
			task.wait()
		end
		firstRoad = lastRoad + 1
	end
end

-- Eases a street's heights so that no stretch is too steep, sharing the change
-- between cutting into the hill and filling below it.
local function limitGrades(heights: { number })
	const MAX_RISE = LOCAL_MAX_GRADE * STEP
	local upper, lower = table.clone(heights), table.clone(heights)
	for index = 2, #heights do
		upper[index] = math.max(upper[index], upper[index - 1] - MAX_RISE)
		lower[index] = math.min(lower[index], lower[index - 1] + MAX_RISE)
	end
	for index = #heights - 1, 1, -1 do
		upper[index] = math.max(upper[index], upper[index + 1] - MAX_RISE)
		lower[index] = math.min(lower[index], lower[index + 1] + MAX_RISE)
	end
	for index in heights do
		heights[index] = (upper[index] + lower[index]) / 2
	end
end

-- Flattens a street around the point where another one joins it.
local function levelAround(road: Road, center: Vector3)
	const HELD_POINTS, EASE_POINTS = 5, 14
	local middle, nearest = 1, math.huge
	for index, point in road.Points do
		local distance = flatten(point - center).Magnitude
		if distance < nearest then
			middle, nearest = index, distance
		end
	end
	local reach = HELD_POINTS + EASE_POINTS
	for index = math.max(middle - reach, 1), math.min(middle + reach, #road.Points) do
		local point = road.Points[index]
		local ease = 1 - math.max(math.abs(index - middle) - HELD_POINTS, 0) / EASE_POINTS
		road.Points[index] = Vector3.new(point.X, point.Y + (center.Y - point.Y) * ease, point.Z)
	end
end

--[[
	Adds planned streets, such as the suburbs'. Run it after anything that was laid out
	around the other roads, so that work stays where it is.
]]
function Module.addPlannedStreets(
	network: Network,
	field: WorldTerrain.Field,
	streets: { WorldLayout.NeighborhoodStreet }
)
	const JOIN_REACH = 64
	const JUNCTION_POINTS, TURNAROUND_POINTS = 5, 7
	local function join(position: Vector2): Hit
		local hit = findNearest(network, position, JOIN_REACH, function(road)
			return road.Class == "Arterial" or road.Class == "Local"
		end)
		if not hit then
			error(`No road near {position} for a neighborhood street to join`)
		end
		if hit.Road.Class == "Local" then
			levelAround(hit.Road, hit.Point)
		end
		return hit
	end

	for _, street in streets do
		local line = WorldLayout.smoothPoints(street.Points, false)
		local startHit = join(line[1])
		local endHit = if street.IsDeadEnd then nil else join(line[#line])
		line[1] = flatten(startHit.Point)
		if endHit then
			line[#line] = flatten(endHit.Point)
		end

		local flat = resample(line)
		local heights = {}
		for index, point in flat do
			heights[index] = field.GetGrade(point.X, point.Y) + 1 + #network.Roads % 5 * 0.01
		end
		limitGrades(heights)
		local points = {}
		for index, point in flat do
			points[index] = Vector3.new(point.X, heights[index], point.Y)
		end
		levelEnd(points, true, startHit.Point.Y - 0.02, JUNCTION_POINTS)
		if endHit then
			levelEnd(points, false, endHit.Point.Y - 0.02, JUNCTION_POINTS)
		else
			levelEnd(points, false, points[#points].Y, TURNAROUND_POINTS)
		end

		local road = createRoad(street.Name, "Local", points)
		road.HasParking = street.HasParking == true
		addJunction(network, line[1])
		if endHit then
			addJunction(network, line[#line])
		else
			road.CulDeSac = points[#points]
		end
		addRoad(network, road)
	end
end

--[[
	Lays out every road from WorldLayout plus the streets grown between them, but
	not the planned ones. Creates no instances.
]]
function Module.createNetworkAsync(field: WorldTerrain.Field): Network
	local network: Network = { Roads = {}, Cells = {}, Junctions = {} }
	addMainRoads(network)
	addBridges(network, field)
	addRamps(network)
	addLocalStreets(network, field)
	return network
end

-- The ground under each neighborhood street and bridge landing, for the terrain
-- to be leveled to.
function Module.getGradedLines(
	network: Network,
	field: WorldTerrain.Field
): { WorldTerrain.GradedLine }
	const LANDING_GAP = 2.5
	local lines = {}
	for _, road in network.Roads do
		if road.Class ~= "Local" and road.Class ~= "Bridge" then
			continue
		end
		local reach = road.Half + road.Walk + 3
		for index = 1, #road.Points - 1, 3 do
			local from = road.Points[index]
			local to = road.Points[math.min(index + 3, #road.Points)]
			if road.Class == "Bridge" then
				local highest = math.max(from.Y, to.Y) - 1
				local ground =
					math.min(field.GetHeight(from.X, from.Z), field.GetHeight(to.X, to.Z))
				if highest - ground > LANDING_GAP then
					continue
				end
			end
			table.insert(lines, {
				From = from - Vector3.yAxis,
				To = to - Vector3.yAxis,
				Reach = reach,
			})
		end
		local turnaround = road.CulDeSac
		if turnaround then
			local center = turnaround - Vector3.yAxis
			table.insert(lines, {
				From = center,
				To = center + Vector3.xAxis,
				Reach = Module.CulDeSacRadius + 5,
			})
		end
	end
	return lines
end

export type Strip = {
	Name: string,
	Lateral: number,
	-- Moves the strip sideways by a different amount at each point.
	Shift: ((index: number) -> number)?,
	Width: number,
	Thickness: number,
	Rise: number,
	Color: Color3,
	Material: Enum.Material?,
	IsMarking: boolean?,
	CanCollide: boolean?,
	MinSteps: number?,
	Keep: ((index: number, point: Vector3) -> boolean)?,
}

function Module.createBox(name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end
local createBox = Module.createBox

local function makeMarking(part: BasePart)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

-- Lays one continuous strip along a road, in as few straight pieces as its
-- bends allow, leaving gaps where Keep refuses.
function Module.layStrip(road: Road, strip: Strip, parent: Instance)
	-- Bridge crests curve upward, where a long straight piece would cut through
	-- the lines painted on it.
	local maxBend = math.cos(math.rad(if road.Class == "Bridge" then 1 else 3))
	-- Short pieces follow the rise and fall of hill streets closely.
	local maxSteps = if road.Class == "Local" then 12 else 60
	local function getPoint(index: number): Vector3
		local shift = if strip.Shift then strip.Shift(index) else 0
		return road.Points[index] + road.Sides[index] * (strip.Lateral + shift)
	end
	-- Carries a run past its last whole step, up to where Keep first refuses.
	local function extend(index: number, neighbor: number): Vector3
		local inside = getPoint(index)
		if strip.IsMarking or not strip.Keep or not road.Points[neighbor] then
			return inside
		end
		local outside = getPoint(neighbor)
		if strip.Keep(index, outside) then
			return inside
		end
		for _ = 1, 5 do
			local middle = inside:Lerp(outside, 0.5)
			if strip.Keep(index, middle) then
				inside = middle
			else
				outside = middle
			end
		end
		return inside
	end
	-- In radians, between a run and the steps before and after it. Measured on the
	-- road's center, since a strip inside a tight bend can fold back on itself.
	local function getSharpestTurn(first: number, last: number): number
		local along = flatten(road.Points[last] - road.Points[first])
		local sharpest = 0
		for _, index in { first - 1, last } do
			if road.Points[index] and road.Points[index + 1] then
				local step = flatten(road.Points[index + 1] - road.Points[index])
				sharpest = math.max(sharpest, along:Angle(step, false))
			end
		end
		return sharpest
	end
	local function finishRun(first: number, last: number)
		if last - first < (strip.MinSteps or 1) then
			return
		end
		local from, to = extend(first, first - 1), extend(last, last + 1)
		-- Inside a tight bend a strip folds back, and the piece would lie across the road.
		const FOLDED = math.rad(50)
		local along = flatten(road.Points[last] - road.Points[first])
		if along:Angle(flatten(to - from), false) > FOLDED then
			return
		end
		local overlap = 0
		if not strip.IsMarking then
			-- Pieces turned from each other open a crack along the outside of a bend.
			const ROOM = 1.4
			local crack = strip.Width * math.tan(getSharpestTurn(first, last) / 2) * ROOM
			overlap = math.max(math.min(strip.Width * 0.06, 2), math.min(crack, strip.Width / 2))
		end
		local rise = Vector3.yAxis * (strip.Rise - strip.Thickness / 2)
		local part = createBox(
			strip.Name,
			Vector3.new(strip.Width, strip.Thickness, (to - from).Magnitude + overlap),
			CFrame.lookAt(from:Lerp(to, 0.5) + rise, to + rise),
			strip.Color
		)
		if strip.Material then
			part.Material = strip.Material
		end
		part.CanCollide = strip.CanCollide ~= false
		if strip.IsMarking then
			makeMarking(part)
		end
		part.Parent = parent
	end

	local runStart = nil :: number?
	for index = 1, #road.Points do
		local canContinue = index < #road.Points
		if canContinue and strip.Keep then
			canContinue = strip.Keep(index, getPoint(index))
				and strip.Keep(index, getPoint(index + 1))
		end
		if runStart and index > runStart then
			local isDone = not canContinue or index - runStart >= maxSteps
			if not isDone then
				local whole = (getPoint(runStart + 1) - getPoint(runStart)).Unit
				local coming = (getPoint(index + 1) - getPoint(index)).Unit
				isDone = whole:Dot(coming) < maxBend
			end
			if isDone then
				finishRun(runStart, index)
				runStart = nil
			end
		end
		if canContinue and not runStart then
			runStart = index
		end
	end
end

local layStrip = Module.layStrip

-- The distance to the nearest other road at about the same height.
function Module.getClearance(network: Network, road: Road, point: Vector3): (number, Road?)
	local hit = findNearest(network, flatten(point), 64, function(other, index)
		return other ~= road and math.abs(other.Points[index].Y - point.Y) < LEVEL_GAP
	end)
	if not hit then
		return math.huge, nil
	end
	return hit.Edge, hit.Road
end
local getClearance = Module.getClearance

local function layDeck(road: Road, parent: Instance)
	local isRaised = road.Class ~= "Arterial" and road.Class ~= "Local"
	layStrip(road, {
		Name = "Road",
		Lateral = 0,
		Width = road.Half * 2,
		Thickness = if isRaised then 3 else 2,
		Rise = 0,
		Color = if road.Class == "Highway" or road.Bridge then HIGHWAY_ASPHALT else ASPHALT,
		Material = Enum.Material.Asphalt,
	}, parent)

	local turnaround = road.CulDeSac
	if turnaround then
		local disc = createBox(
			"CulDeSac",
			Vector3.new(2, Module.CulDeSacRadius * 2, Module.CulDeSacRadius * 2),
			CFrame.new(turnaround - Vector3.yAxis * 0.98) * CFrame.Angles(0, 0, math.pi / 2),
			ASPHALT
		)
		disc.Shape = Enum.PartType.Cylinder
		disc.Material = Enum.Material.Asphalt
		disc.Parent = parent
	end
end

local function laySidewalks(network: Network, road: Road, parent: Instance)
	for _, side in { -1, 1 } do
		layStrip(road, {
			Name = "Sidewalk",
			Lateral = side * (road.Half + road.Walk / 2),
			Width = road.Walk,
			Thickness = 3,
			Rise = 0.6,
			Color = SIDEWALK,
			Material = Enum.Material.Concrete,
			Keep = function(_, point)
				local turnaround = road.CulDeSac
				if turnaround and (point - turnaround).Magnitude < Module.CulDeSacRadius + 1 then
					return false
				end
				return getClearance(network, road, point) > 0
			end,
		}, parent)
	end
end

function Module.layDashes(
	network: Network,
	road: Road,
	lateral: number,
	color: Color3,
	parent: Instance
)
	layStrip(road, {
		Name = "LaneLine",
		Lateral = lateral,
		Width = 0.7,
		Thickness = 0.1,
		Rise = 0.09,
		Color = color,
		IsMarking = true,
		Keep = function(index, point)
			return index % 8 < 3
				and (road.Class == "Highway" or getClearance(network, road, point) > 24)
		end,
	}, parent)
end

local layDashes = Module.layDashes

local function layParkingMarks(network: Network, road: Road, parent: Instance)
	const SPACE_STEPS = 4
	const LANE = 8
	for index = 8, #road.Points - 8, SPACE_STEPS do
		for _, side in { -1, 1 } do
			local center = road.Points[index] + road.Sides[index] * side * (road.Half - LANE / 2)
			if getClearance(network, road, center) < 34 then
				continue
			end
			local mark = createBox(
				"ParkingLine",
				Vector3.new(LANE, 0.1, 0.6),
				CFrame.lookAlong(
					center + Vector3.yAxis * 0.04,
					road.Points[index + 1] - road.Points[index]
				),
				WHITE
			)
			makeMarking(mark)
			mark.Parent = parent
		end
	end
end

local function createSignal(isGreen: boolean): Model
	local model = Instance.new("Model")
	model.Name = "TrafficSignal"
	local dark = Color3.fromRGB(45, 48, 50)
	local pole = createBox("Pole", Vector3.new(1, 24, 1), CFrame.new(0, 12, 0), dark)
	pole.Parent = model
	local arm = createBox("Arm", Vector3.new(20, 0.7, 0.7), CFrame.new(-10, 23, 0), dark)
	arm.Parent = model
	-- The head faces +Z, toward the traffic that has to read it.
	local head = createBox("Head", Vector3.new(2.6, 7, 1.6), CFrame.new(-17, 21, 0.4), dark)
	head.Parent = model
	for index, color in
		{
			Color3.fromRGB(255, 60, 50),
			Color3.fromRGB(255, 190, 60),
			Color3.fromRGB(70, 230, 110),
		}
	do
		local isLit = index == (if isGreen then 3 else 1)
		local light = createBox(
			`Light{index}`,
			Vector3.new(1.6, 1.6, 0.3),
			CFrame.new(-17, 23.2 - (index - 1) * 2.2, 1.3),
			if isLit then color else color:Lerp(Color3.new(0, 0, 0), 0.7)
		)
		if isLit then
			light.Material = Enum.Material.Neon
		end
		makeMarking(light)
		light.Parent = model
	end
	model.PrimaryPart = pole
	return model
end

local function layApproach(
	road: Road,
	boundary: number,
	away: number,
	signal: Model?,
	parent: Instance
)
	local stopIndex = boundary + away * (if signal then 4 else 2)
	if stopIndex < 2 or stopIndex > #road.Points - 1 then
		return
	end
	-- Direction of travel is toward the junction, and traffic keeps right.
	local travel = (road.Points[stopIndex] - road.Points[stopIndex + away]).Unit
	local right = Vector3.new(-travel.Z, 0, travel.X).Unit
	local lift = Vector3.yAxis * 0.05
	local line = createBox(
		"StopLine",
		Vector3.new(road.Half - 1, 0.1, 1.6),
		CFrame.lookAlong(road.Points[stopIndex] + right * road.Half / 2 + lift, travel),
		WHITE
	)
	makeMarking(line)
	line.Parent = parent
	if not signal then
		return
	end

	local walkCenter = road.Points[boundary + away * 2]
	const STRIPE_SPACING = 7
	for offset = -road.Half + 4, road.Half - 4, STRIPE_SPACING do
		local stripe = createBox(
			"CrosswalkStripe",
			Vector3.new(3.2, 0.1, 9),
			CFrame.lookAlong(walkCenter + right * offset + lift, travel),
			WHITE
		)
		makeMarking(stripe)
		stripe.Parent = parent
	end

	local model = signal:Clone()
	local base = walkCenter + right * (road.Half + 3) + Vector3.yAxis * 0.5
	model:PivotTo(CFrame.lookAlong(base, Vector3.new(travel.X, 0, travel.Z)))
	model.Parent = parent
end

local function layJunctions(network: Network, road: Road, signals: { Model }, parent: Instance)
	-- A bridge carries straight on into the road it meets, so only roads that run
	-- across its line count, seen from a little farther back.
	local isBridge = road.Class == "Bridge"
	local reach = if isBridge then 32 else 3
	local function isInside(index: number): boolean
		for _, lateral in { -road.Half, 0, road.Half } do
			local point = road.Points[index] + road.Sides[index] * lateral
			local hit = findNearest(network, flatten(point), 64, function(other, otherIndex)
				return other ~= road
					and other.Class == "Arterial"
					and math.abs(other.Points[otherIndex].Y - point.Y) < LEVEL_GAP
					and not (
						isBridge
						and math.abs(other.Sides[otherIndex]:Dot(road.Sides[index])) > 0.9
					)
			end)
			if hit and hit.Edge < reach then
				return true
			end
		end
		return false
	end

	local hasSignals = road.Class == "Arterial" or isBridge
	local wasInside = isInside(1)
	local enteredAt = if wasInside then 1 else 0
	for index = 2, #road.Points do
		local inside = isInside(index)
		if inside and not wasInside then
			enteredAt = index
		end
		if wasInside and not inside then
			-- The road that carries on through the junction gets the green.
			local signal = signals[if enteredAt > 1 then 1 else 2]
			if enteredAt > 1 then
				layApproach(road, enteredAt, -1, if hasSignals then signal else nil, parent)
			end
			layApproach(road, index - 1, 1, if hasSignals then signal else nil, parent)
		end
		wasInside = inside
	end
	if wasInside and enteredAt > 1 then
		layApproach(road, enteredAt, -1, if hasSignals then signals[2] else nil, parent)
	end
end

local function layHighwayParts(network: Network, road: Road, parent: Instance)
	local isRamp = road.Class == "Ramp"
	for _, side in { -1, 1 } do
		layStrip(road, {
			Name = "Barrier",
			Lateral = side * (road.Half - 0.75),
			Width = 1.5,
			Thickness = 5,
			Rise = 3.5,
			Color = CONCRETE,
			Material = Enum.Material.Concrete,
			Keep = function(_, point)
				local hit = findNearest(network, flatten(point), 64, function(other, index)
					return other ~= road
						and other.Class ~= "Bridge"
						and math.abs(other.Points[index].Y - point.Y) < 6
				end)
				return not hit or hit.Edge > (if isRamp then 0.5 else 1)
			end,
		}, parent)
	end
	if not isRamp then
		layStrip(road, {
			Name = "MedianBarrier",
			Lateral = 0,
			Width = 2,
			Thickness = 5,
			Rise = 3.5,
			Color = CONCRETE,
			Material = Enum.Material.Concrete,
			Keep = function(index)
				return index > 14
			end,
		}, parent)
		for _, lateral in { -26, -14, 14, 26 } do
			layDashes(network, road, lateral, WHITE, parent)
		end
	end

	const PIER_STEPS = 18
	for index = PIER_STEPS, #road.Points - 1, PIER_STEPS do
		local top = road.Points[index].Y - 3
		local ground = WorldLayout.LandY - 2
		if top - ground < 8 then
			continue
		end
		local position = flatten(road.Points[index])
		local reach = if isRamp then 5 else 26
		local below = findNearest(network, position, 64, function(other, otherIndex)
			return other ~= road and other.Points[otherIndex].Y < top - 8
		end)
		if below and below.Edge - below.Road.Walk < reach then
			continue
		end
		local pier = createBox(
			"Pier",
			Vector3.new(reach * 2, top - ground, 6),
			CFrame.lookAlong(
				Vector3.new(position.X, (top + ground) / 2, position.Y),
				(road.Points[index + 1] - road.Points[index]) * Vector3.new(1, 0, 1)
			),
			CONCRETE
		)
		pier.Material = Enum.Material.Concrete
		pier.Parent = parent
	end
end

--[[
	Builds the parts for a road network: surfaces, sidewalks, medians, markings,
	crosswalks, traffic signals, barriers, and piers.
]]
function Module.buildAsync(network: Network, parent: Instance)
	local folders = {}
	for _, class in { "Highway", "Ramp", "Arterial", "Local", "Bridge" } do
		local folder = Instance.new("Folder")
		folder.Name = `{class}Roads`
		folder.Parent = parent
		folders[class] = folder
	end
	local signals = { createSignal(true), createSignal(false) }

	for _, road in network.Roads do
		local model = Instance.new("Model")
		model.Name = road.Name
		layDeck(road, model)
		if road.Walk > 0 then
			laySidewalks(network, road, model)
		end
		if road.Class == "Highway" or road.Class == "Ramp" then
			layHighwayParts(network, road, model)
		elseif road.Class == "Arterial" then
			layStrip(road, {
				Name = "Median",
				Lateral = 0,
				Width = WorldLayout.MedianWidth,
				Thickness = 2.4,
				Rise = 0.7,
				Color = MEDIAN,
				Material = Enum.Material.Grass,
				MinSteps = 4,
				Keep = function(_, point)
					return getClearance(network, road, point) > 26
				end,
			}, model)
			local laneCenter = WorldLayout.MedianWidth / 2 + 12
			layDashes(network, road, -laneCenter, WHITE, model)
			layDashes(network, road, laneCenter, WHITE, model)
		elseif road.Class == "Local" then
			layDashes(network, road, 0, YELLOW, model)
			if road.HasParking then
				layParkingMarks(network, road, model)
			end
		end
		if road.Class ~= "Highway" then
			layJunctions(network, road, signals, model)
		end
		model.Parent = folders[road.Class]
		task.wait()
	end
end

--[[
	Builds a parking lot beside a road, its long side along that road, with a
	driveway to the curb, which is any point along the road's edge.
]]
function Module.buildParkingLot(
	field: WorldTerrain.Field,
	center: Vector2,
	size: Vector2,
	forward: Vector2,
	curb: Vector3,
	parent: Instance
)
	local toRoad = flatten(curb) - center
	local inward = Vector2.new(-forward.Y, forward.X)
	if inward:Dot(toRoad) < 0 then
		inward = -inward
	end
	local y = field.GetHeight(center.X, center.Y) + 1
	local function place(along: number, across: number): Vector3
		local flat = center + forward * along + inward * across
		return Vector3.new(flat.X, y, flat.Y)
	end
	local facing = Vector3.new(forward.X, 0, forward.Y)

	local model = Instance.new("Model")
	model.Name = "ParkingLot"
	local surface = createBox(
		"Surface",
		Vector3.new(size.X, 2, size.Y),
		CFrame.lookAlong(place(0, 0) - Vector3.yAxis, facing),
		ASPHALT
	)
	surface.Material = Enum.Material.Asphalt
	surface.Parent = model

	-- A little higher than the sidewalk, which it crosses to reach the road.
	local reach = toRoad:Dot(inward) - size.X / 2
	local driveway = createBox(
		"Driveway",
		Vector3.new(reach, 2, 24),
		CFrame.lookAlong(place(0, size.X / 2 + reach / 2) - Vector3.yAxis * 0.35, facing),
		ASPHALT
	)
	driveway.Material = Enum.Material.Asphalt
	driveway.Parent = model

	const STALL = 11
	const STALL_DEPTH = 20
	for along = -size.Y / 2 + 6, size.Y / 2 - 6, STALL do
		for _, side in { -1, 1 } do
			if side == 1 and math.abs(along) < 16 then
				continue
			end
			local line = createBox(
				"ParkingLine",
				Vector3.new(STALL_DEPTH, 0.1, 0.6),
				CFrame.lookAlong(
					place(along, side * (size.X - STALL_DEPTH) / 2) + Vector3.yAxis * 0.05,
					facing
				),
				WHITE
			)
			makeMarking(line)
			line.Parent = model
		end
	end
	model.Parent = parent
end

return Module

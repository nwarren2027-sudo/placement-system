--!strict
--!native

const WorldLayout = require("./WorldLayout")

const HALF = WorldLayout.OceanHalfExtent
const CELL = 4
const CHUNK = 128
const COLUMNS = CHUNK / CELL
const COARSE = 32
const COARSE_COUNT = HALF * 2 / COARSE + 1
const OCEAN_CHUNK = 512
const FAR_FROM_LAND = -450
const BOTTOM_Y = -48
const SHELF_WIDTH = 320
const BEACH_RUN = 75
-- Open beaches climb slowly over a distance that grows with their sand.
const WIDE_BEACH_RUN, WIDEST_BEACH_RUN = 85, 170
-- Roads and buildings stay flat within the first distance; hills are at full
-- height past the second.
const ROAD_FLAT, ROAD_CLEAR = 90, 300

const GRADE_CELL = 128
const GRADE_BLEND = 45
-- Wider, so a yard cut into a hilltop ends in a slope and not a cliff.
const PAD_BLEND = 80
const GRADE_BLUR_PASSES = 2

const AIR = Enum.Material.Air
const SAND = Enum.Material.Sand

-- A stretch of road. From and To give the height of the ground beneath it, which
-- is level for Reach studs to either side.
export type GradedLine = { From: Vector3, To: Vector3, Reach: number }
-- A house lot. The ground is level around the house at Frame, which faces the
-- street, and from Front studs ahead of it slopes to meet the curb.
export type Pad = {
	Frame: CFrame,
	HalfWidth: number,
	Back: number,
	Front: number,
	Curb: number,
	CurbLevel: number,
	-- How much the curb climbs for each stud to the right.
	CurbSlope: number,
}
export type Field = {
	GetHeight: (x: number, z: number) -> number,
	GetCoast: (x: number, z: number) -> number,
	GetColumn: (x: number, z: number) -> (number, Enum.Material),
	GetRoad: (position: Vector2) -> (number, Vector2),
	GetSandWidth: (x: number, z: number) -> number,
	GetGrade: (x: number, z: number) -> number,
	IsMarsh: (x: number, z: number) -> boolean,
	SetGradedLines: (lines: { GradedLine }) -> (),
	-- Levels the ground under house lots, giving way to the streets beside them.
	SetPads: (pads: { Pad }) -> (),
}
type Segment = { From: Vector2, To: Vector2, HalfWidth: number }

local function smoothstep(low: number, high: number, value: number): number
	local t = math.clamp((value - low) / (high - low), 0, 1)
	return t * t * (3 - 2 * t)
end

local function getSegmentDistance(point: Vector2, from: Vector2, to: Vector2): number
	local along = to - from
	local t = math.clamp((point - from):Dot(along) / along:Dot(along), 0, 1)
	return (point - from - along * t).Magnitude
end

-- Positive inside the outline, negative outside.
local function getSignedDistance(point: Vector2, outline: { Vector2 }): number
	local distance, isInside = math.huge, false
	local from = outline[#outline]
	for _, to in outline do
		distance = math.min(distance, getSegmentDistance(point, from, to))
		if (from.Y > point.Y) ~= (to.Y > point.Y) then
			local crossing = from.X + (point.Y - from.Y) / (to.Y - from.Y) * (to.X - from.X)
			if point.X < crossing then
				isInside = not isInside
			end
		end
		from = to
	end
	return if isInside then distance else -distance
end

local function getRoadSegments(): { Segment }
	local segments = {}
	for _, route in WorldLayout.Routes do
		if route.Class == "BoatRoute" then
			continue
		end
		local points = WorldLayout.smoothPoints(route.Points, false)
		if route.Class == "Bridge" then
			-- Only the landings touch the ground.
			local ramp = (points[#points] - points[1]).Unit * 200
			table.insert(segments, { From = points[1], To = points[1] + ramp, HalfWidth = 32 })
			table.insert(
				segments,
				{ From = points[#points] - ramp, To = points[#points], HalfWidth = 32 }
			)
			continue
		end
		local halfWidth = WorldLayout.RouteWidths[route.Class] / 2
		for index = 1, #points - 1 do
			table.insert(
				segments,
				{ From = points[index], To = points[index + 1], HalfWidth = halfWidth }
			)
		end
	end
	return segments
end

local function getZoneWeight(zones: { WorldLayout.Zone }, point: Vector2): number
	local weight = 0
	for _, zone in zones do
		local distance = (point - zone.Center).Magnitude
		weight = math.max(weight, 1 - smoothstep(zone.Radius * 0.7, zone.Radius, distance))
	end
	return weight
end

local Module = {}

--[[
	Computes the shape of the land from WorldLayout without touching the
	workspace. GetHeight gives the ground's Y at any point, GetCoast the distance
	inland (negative at sea), and GetRoad the distance to the nearest road edge
	and that road's direction.
]]
function Module.createFieldAsync(): Field
	local segments = getRoadSegments()
	local outlines = {}
	for index, landmass in WorldLayout.Landmasses do
		outlines[index] = WorldLayout.smoothPoints(landmass.Outline, true)
	end

	local function getRoad(position: Vector2): (number, Vector2)
		local nearest, direction = math.huge, Vector2.xAxis
		for _, segment in segments do
			local distance = getSegmentDistance(position, segment.From, segment.To)
				- segment.HalfWidth
			if distance < nearest then
				nearest = distance
				direction = (segment.To - segment.From).Unit
			end
		end
		return nearest, direction
	end

	local size = COARSE_COUNT * COARSE_COUNT
	local coasts = table.create(size, 0)
	local walls = table.create(size, 0)
	local roughness = table.create(size, 0)
	local swells = table.create(size, 0)
	local rises = table.create(size, 0)
	local marshes = table.create(size, 0)
	local pavings = table.create(size, 0)
	local sandWidths = table.create(size, 0)
	local landNames = table.create(size, "")
	local landMaterials = table.create(size, SAND) :: { Enum.Material }

	for row = 0, COARSE_COUNT - 1 do
		for column = 0, COARSE_COUNT - 1 do
			local index = row * COARSE_COUNT + column + 1
			local point = Vector2.new(column * COARSE - HALF, row * COARSE - HALF)
			local coast, nearest = -math.huge, WorldLayout.Landmasses[1]
			for landIndex, landmass in WorldLayout.Landmasses do
				local distance = getSignedDistance(point, outlines[landIndex])
				if distance > coast then
					coast, nearest = distance, landmass
				end
			end
			coasts[index] = coast
			landNames[index] = nearest.Name
			landMaterials[index] = nearest.Material
			sandWidths[index] = nearest.SandWidth
			if nearest.Name == "SolmareBeach" and point.X > 2050 then
				sandWidths[index] = 235
			end
			if coast < FAR_FROM_LAND then
				continue
			end

			local roadDistance = getRoad(point)
			local roadEase = smoothstep(ROAD_FLAT, ROAD_CLEAR, roadDistance)
			walls[index] = getZoneWeight(WorldLayout.Seawalls, point)

			-- Docks and bridges were placed on the plain outline, so the coast
			-- keeps its planned line around them.
			local dockEase = 1
			for _, dock in WorldLayout.Docks do
				local distance = (point - dock.Position).Magnitude
				dockEase = math.min(dockEase, smoothstep(130, 330, distance))
			end
			local calm = math.min(1 - walls[index], smoothstep(40, 200, roadDistance), dockEase)
			marshes[index] = getZoneWeight(WorldLayout.Marshes, point) * roadEase * dockEase
			roughness[index] = calm
			-- The small islands sit too close together to grow.
			if nearest.Name == "Mainland" or nearest.Name == "SolmareBeach" then
				swells[index] = calm
			end

			local rise = 0
			for _, hill in WorldLayout.Hills do
				local distance = (point - hill.Center).Magnitude
				rise += hill.Height * (1 - smoothstep(hill.Radius * 0.15, hill.Radius, distance))
			end
			-- Prison Island is a plateau, with its road up on top.
			rises[index] = if nearest.Name == "PrisonIsland" then rise else rise * roadEase

			if nearest.Name == "SolmareBeach" then
				pavings[index] = WorldLayout.BeachDistrict.Paving
			elseif nearest.Name == "Mainland" then
				local district = WorldLayout.getDistrictAt(point)
				pavings[index] = if district then district.Paving else 0
			end
		end
		if row % 24 == 0 then
			task.wait()
		end
	end

	local function locate(x: number, z: number): (number, number, number)
		local gridX = math.clamp((x + HALF) / COARSE, 0, COARSE_COUNT - 1.001)
		local gridZ = math.clamp((z + HALF) / COARSE, 0, COARSE_COUNT - 1.001)
		local column, row = math.floor(gridX), math.floor(gridZ)
		return row * COARSE_COUNT + column + 1, gridX - column, gridZ - row
	end

	local function sample(values: { number }, index: number, fractionX: number, fractionZ: number)
		local top = values[index] + (values[index + 1] - values[index]) * fractionX
		local below = index + COARSE_COUNT
		local bottom = values[below] + (values[below + 1] - values[below]) * fractionX
		return top + (bottom - top) * fractionZ
	end

	-- Some stretches of beach swell seaward and take over more of the shore.
	local function getSwell(x: number, z: number): number
		local index, fx, fz = locate(x, z)
		return sample(swells, index, fx, fz)
			* smoothstep(-0.15, 0.6, math.noise(x / 700, z / 700, 13))
			* 150
	end

	local function getCoast(x: number, z: number): number
		local index, fx, fz = locate(x, z)
		local rough = sample(roughness, index, fx, fz)
		return sample(coasts, index, fx, fz)
			+ rough * (math.noise(x / 520, z / 520, 1) * 80 + math.noise(x / 210, z / 210, 2) * 14)
			+ getSwell(x, z)
	end

	local function getSandWidth(x: number, z: number): number
		local index, fx, fz = locate(x, z)
		local width = sample(sandWidths, index, fx, fz)
		if width < 20 then
			return width
		end
		return width + getSwell(x, z) * 1.5
	end

	local function getNaturalColumn(x: number, z: number): (number, Enum.Material)
		local index, fx, fz = locate(x, z)
		local coast = getCoast(x, z)
		local wall = sample(walls, index, fx, fz)
		local rise = sample(rises, index, fx, fz)
		local marsh = sample(marshes, index, fx, fz) * smoothstep(-90, 10, coast)
		local landY = WorldLayout.LandY

		local beachY, wallY = landY, landY
		if coast < 0 then
			local t = math.min(-coast / SHELF_WIDTH, 1)
			beachY = WorldLayout.SeabedY * t * (2 - t)
			wallY = if coast > -10 then landY + coast * 2.6 else math.min(-16, beachY)
		elseif coast < BEACH_RUN then
			beachY = landY * math.sin(coast / BEACH_RUN * math.pi / 2)
		end
		-- Away from docks and roads the sand meets the water at a gentle slope. Any
		-- flatter and the voxel grid shows as a ragged waterline.
		local openBeach = sample(roughness, index, fx, fz)
		if openBeach > 0 then
			local gentleY
			if coast < 0 then
				local t = math.min(-coast / SHELF_WIDTH, 1)
				gentleY = WorldLayout.SeabedY * (0.8 * t + 0.2 * smoothstep(0, 1, t))
			else
				local run = math.clamp(getSandWidth(x, z) * 0.75, WIDE_BEACH_RUN, WIDEST_BEACH_RUN)
				local t = math.min(coast / run, 1)
				gentleY = landY * math.sin(t * math.pi / 2)
				gentleY += math.noise(x / 80, z / 80, 17) * 4 * t * (1 - t)
			end
			beachY += (gentleY - beachY) * openBeach
		end
		local height = beachY + (wallY - beachY) * wall
		local rolling = 1 + math.noise(x / 170, z / 170, 5) * 0.7
		height += rise * smoothstep(30, 210, coast) * (if rise > 0 then rolling else 1)
		local marshY = 0.6 + math.noise(x / 85, z / 85, 7) * 11
		height += (marshY - height) * marsh

		local landName = landNames[index]
		local grain = math.noise(x / 60, z / 60, 9)
		local material = landMaterials[index]
		if wall > 0.5 and coast < 26 then
			material = Enum.Material.Concrete
		elseif marsh > 0.35 then
			material = if marshY < 1.5 then Enum.Material.Mud else Enum.Material.LeafyGrass
		elseif landName == "PrisonIsland" then
			material = if coast < 80 + grain * 50 then Enum.Material.Rock else Enum.Material.Ground
		elseif landName == "RemoteIsland" and coast < 60 and grain > 0.05 then
			material = Enum.Material.Rock
		elseif coast < getSandWidth(x, z) + grain * 24 then
			material = SAND
		elseif height < 4 then
			material = Enum.Material.Mud
		elseif sample(pavings, index, fx, fz) + grain * 0.8 > 0.5 then
			material = Enum.Material.Pavement
		elseif landName == "SolmareBeach" or landName == "ResortIsland" then
			material = Enum.Material.Grass
		elseif height > 70 + grain * 60 then
			material = Enum.Material.LeafyGrass
		end
		return height, if coast < -30 then SAND else material
	end

	-- Averaged natural height. Streets take their height from it, so any two that
	-- cross agree on how high the crossing is.
	local grades = table.create(size, WorldLayout.LandY)
	for index = 1, size do
		if coasts[index] > 0 then
			local column = (index - 1) % COARSE_COUNT
			local row = (index - 1) // COARSE_COUNT
			local height = getNaturalColumn(column * COARSE - HALF, row * COARSE - HALF)
			grades[index] = math.max(height, WorldLayout.LandY - 1)
		end
	end
	for _ = 1, GRADE_BLUR_PASSES do
		local blurred = table.clone(grades)
		for row = 1, COARSE_COUNT - 2 do
			for column = 1, COARSE_COUNT - 2 do
				local index = row * COARSE_COUNT + column + 1
				local total = 0
				for rowOffset = -COARSE_COUNT, COARSE_COUNT, COARSE_COUNT do
					total += grades[index + rowOffset - 1]
					total += grades[index + rowOffset]
					total += grades[index + rowOffset + 1]
				end
				blurred[index] = total / 9
			end
		end
		grades = blurred
	end

	local function getGrade(x: number, z: number): number
		local index, fx, fz = locate(x, z)
		return sample(grades, index, fx, fz)
	end

	local channels = {}
	for _, channel in WorldLayout.Channels do
		local points = WorldLayout.smoothPoints(channel.Points, false)
		local margin = Vector2.one * (channel.Width / 2 + channel.Bank)
		local low, high = points[1], points[1]
		for _, point in points do
			low, high = low:Min(point), high:Max(point)
		end
		table.insert(channels, {
			Points = points,
			Width = channel.Width,
			Bank = channel.Bank,
			Floor = channel.Floor,
			Low = low - margin,
			High = high + margin,
		})
	end

	local linesByCell: { [number]: { GradedLine }? } = {}
	local padsByCell: { [number]: { Pad }? } = {}
	local function getCellKey(cellX: number, cellZ: number): number
		return cellX * 4096 + cellZ
	end

	-- Files an item under every cell within reach of the box between two corners.
	local function addToCells<T>(
		byCell: { [number]: { T }? },
		item: T,
		from: Vector3,
		to: Vector3,
		reach: number
	)
		local margin = Vector3.one * reach
		local low, high = from:Min(to) - margin, from:Max(to) + margin
		for cellX = low.X // GRADE_CELL, high.X // GRADE_CELL do
			for cellZ = low.Z // GRADE_CELL, high.Z // GRADE_CELL do
				local key = getCellKey(cellX, cellZ)
				local cell: { T } = byCell[key] or {}
				byCell[key] = cell
				table.insert(cell, item)
			end
		end
	end

	local function setGradedLines(lines: { GradedLine })
		linesByCell = {}
		for _, line in lines do
			addToCells(linesByCell, line, line.From, line.To, line.Reach + GRADE_BLEND)
		end
	end

	local function setPads(pads: { Pad })
		padsByCell = {}
		for _, pad in pads do
			local front = pad.Frame * Vector3.new(0, 0, -pad.Curb)
			local back = pad.Frame * Vector3.new(0, 0, pad.Back)
			addToCells(padsByCell, pad, front, back, pad.HalfWidth + PAD_BLEND)
		end
	end

	-- The distance past a lot's edge, negative inside it, and its level there.
	local function measurePad(pad: Pad, x: number, z: number): (number, number)
		local spot = pad.Frame:PointToObjectSpace(Vector3.new(x, pad.Frame.Y, z))
		local ahead = -spot.Z
		local pastX = math.abs(spot.X) - pad.HalfWidth
		local pastZ = math.max(ahead - pad.Curb, -ahead - pad.Back)
		local outX, outZ = math.max(pastX, 0), math.max(pastZ, 0)
		local distance = math.sqrt(outX * outX + outZ * outZ) + math.min(math.max(pastX, pastZ), 0)
		local curb = pad.CurbLevel
			+ pad.CurbSlope * math.clamp(spot.X, -pad.HalfWidth, pad.HalfWidth)
		local t = math.clamp((ahead - pad.Front) / (pad.Curb - pad.Front), 0, 1)
		return distance, pad.Frame.Y + (curb - pad.Frame.Y) * t
	end

	-- The distance past a line's edge, negative inside it, and its level there.
	local function measureLine(line: GradedLine, x: number, z: number): (number, number)
		local fromX, fromZ = line.From.X, line.From.Z
		local alongX, alongZ = line.To.X - fromX, line.To.Z - fromZ
		local lengthSquared = alongX * alongX + alongZ * alongZ
		local t = math.clamp(((x - fromX) * alongX + (z - fromZ) * alongZ) / lengthSquared, 0, 1)
		local offsetX, offsetZ = x - fromX - alongX * t, z - fromZ - alongZ * t
		return math.sqrt(offsetX * offsetX + offsetZ * offsetZ) - line.Reach,
			line.From.Y + (line.To.Y - line.From.Y) * t
	end

	local function getColumn(x: number, z: number): (number, Enum.Material)
		local height, material = getNaturalColumn(x, z)
		local key = getCellKey(x // GRADE_CELL, z // GRADE_CELL)
		local nearest = math.huge
		local lines = linesByCell[key]
		if lines then
			local level = height
			for _, line in lines do
				local distance, lineLevel = measureLine(line, x, z)
				if distance < nearest then
					nearest, level = distance, lineLevel
				end
			end
			height += (level - height) * (1 - smoothstep(0, GRADE_BLEND, nearest))
		end

		local pads = padsByCell[key]
		if pads then
			const ROAD_EDGE = 12
			-- Neighboring lots sit at different heights, so the ground between two
			-- takes a share of each, more from the closer one.
			local total, weights, closest = 0, 0, math.huge
			for _, pad in pads do
				local distance, level = measurePad(pad, x, z)
				local weight = 1 / math.max(distance, 0.5) ^ 2
				total += level * weight
				weights += weight
				closest = math.min(closest, distance)
			end
			local blend = (1 - smoothstep(0, PAD_BLEND, closest))
				* smoothstep(0, ROAD_EDGE, nearest)
			height += (total / weights - height) * blend
			if closest < 4 then
				material = Enum.Material.Grass
			end
		end

		for _, channel in channels do
			if
				x < channel.Low.X
				or z < channel.Low.Y
				or x > channel.High.X
				or z > channel.High.Y
			then
				continue
			end
			local point, distance = Vector2.new(x, z), math.huge
			for index = 1, #channel.Points - 1 do
				local from, to = channel.Points[index], channel.Points[index + 1]
				distance = math.min(distance, getSegmentDistance(point, from, to))
			end
			local share = 1
				- smoothstep(channel.Width / 2, channel.Width / 2 + channel.Bank, distance)
			if share > 0 and height > channel.Floor then
				height += (channel.Floor - height) * share
				material = if height < 1 then Enum.Material.Mud else material
			end
		end
		return height, material
	end

	local function getHeight(x: number, z: number): number
		return (getColumn(x, z))
	end

	local function isMarsh(x: number, z: number): boolean
		local index, fx, fz = locate(x, z)
		return sample(marshes, index, fx, fz) > 0.08
	end

	return {
		GetHeight = getHeight,
		GetCoast = getCoast,
		GetColumn = getColumn,
		GetRoad = getRoad,
		GetSandWidth = getSandWidth,
		GetGrade = getGrade,
		IsMarsh = isMarsh,
		SetGradedLines = setGradedLines,
		SetPads = setPads,
	}
end

local function fillOcean(centerX: number, centerZ: number, size: number)
	local seabedY = WorldLayout.SeabedY
	-- The top is 2 lower than the seabed because a filled block's surface draws
	-- 2 studs above it.
	workspace.Terrain:FillBlock(
		CFrame.new(centerX, (BOTTOM_Y + seabedY - 2) / 2, centerZ),
		Vector3.new(size, seabedY - 2 - BOTTOM_Y, size),
		SAND
	)
	workspace.Terrain:FillBlock(
		CFrame.new(centerX, (seabedY - 2) / 2, centerZ),
		Vector3.new(size, 2 - seabedY, size),
		Enum.Material.Water
	)
end

local function writeChunk(field: Field, minX: number, minZ: number)
	local heights, materials = table.create(COLUMNS), table.create(COLUMNS)
	local highest = 0
	for column = 1, COLUMNS do
		local columnHeights = table.create(COLUMNS, 0)
		local columnMaterials = table.create(COLUMNS, SAND) :: { Enum.Material }
		for row = 1, COLUMNS do
			local height, material =
				field.GetColumn(minX + (column - 0.5) * CELL, minZ + (row - 0.5) * CELL)
			columnHeights[row] = height
			columnMaterials[row] = material
			highest = math.max(highest, height)
		end
		heights[column] = columnHeights
		materials[column] = columnMaterials
	end

	local layers = math.ceil((highest - BOTTOM_Y) / CELL) + 1
	local solidMaterials = table.create(COLUMNS)
	local solids = table.create(COLUMNS)
	local liquids = table.create(COLUMNS)
	for column = 1, COLUMNS do
		local materialPlane = table.create(layers)
		local solidPlane = table.create(layers)
		local liquidPlane = table.create(layers)
		for layer = 1, layers do
			local centerY = BOTTOM_Y + (layer - 0.5) * CELL
			local isUnderSea = centerY < 0
			local materialRow = table.create(COLUMNS, AIR) :: { Enum.Material }
			local solidRow = table.create(COLUMNS, 0)
			local liquidRow = table.create(COLUMNS, 0)
			for row = 1, COLUMNS do
				local solid = math.clamp((heights[column][row] - centerY) / CELL, 0, 1)
				if solid > 0 then
					materialRow[row] = materials[column][row]
					solidRow[row] = solid
				end
				if isUnderSea and solid < 1 then
					liquidRow[row] = 1
				end
			end
			materialPlane[layer] = materialRow
			solidPlane[layer] = solidRow
			liquidPlane[layer] = liquidRow
		end
		solidMaterials[column] = materialPlane
		solids[column] = solidPlane
		liquids[column] = liquidPlane
	end
	workspace.Terrain:WriteVoxelChannels(
		Region3.new(
			Vector3.new(minX, BOTTOM_Y, minZ),
			Vector3.new(minX + CHUNK, BOTTOM_Y + layers * CELL, minZ + CHUNK)
		),
		CELL,
		{
			SolidMaterial = solidMaterials,
			SolidOccupancy = solids,
			LiquidOccupancy = liquids,
		}
	)
end

function Module.writeAsync(field: Field)
	workspace.Terrain:Clear()
	local horizon = WorldLayout.HorizonHalfExtent
	for x = -horizon, horizon - OCEAN_CHUNK, OCEAN_CHUNK do
		for z = -horizon, horizon - OCEAN_CHUNK, OCEAN_CHUNK do
			fillOcean(x + OCEAN_CHUNK / 2, z + OCEAN_CHUNK / 2, OCEAN_CHUNK)
		end
		task.wait()
	end

	local lastYield = os.clock()
	for minX = -HALF, HALF - CHUNK, CHUNK do
		for minZ = -HALF, HALF - CHUNK, CHUNK do
			if field.GetCoast(minX + CHUNK / 2, minZ + CHUNK / 2) < FAR_FROM_LAND + 20 then
				continue
			end
			writeChunk(field, minX, minZ)
			if os.clock() - lastYield > 0.2 then
				task.wait()
				lastYield = os.clock()
			end
		end
	end
end

return Module

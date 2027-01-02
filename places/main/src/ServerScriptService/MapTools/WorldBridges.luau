--!strict

const WorldLayout = require("./WorldLayout")
const WorldRoads = require("./WorldRoads")
const WorldTerrain = require("./WorldTerrain")

const EDGE_WIDTH = 3
const DECK_DEPTH = 8
const PIER_STEPS = 22
const LIGHT_STEPS = 20
const SIGN_STEP = 20
const TAPER_STEPS = 30

const CONCRETE = Color3.fromRGB(196, 193, 186)
const PALE_STEEL = Color3.fromRGB(232, 236, 238)
const TEAL_STEEL = Color3.fromRGB(64, 150, 156)
const DARK_STEEL = Color3.fromRGB(92, 100, 106)
const POLE = Color3.fromRGB(70, 74, 78)
const SIGN_GREEN = Color3.fromRGB(22, 104, 74)
const WHITE = Color3.fromRGB(235, 235, 230)
const YELLOW = Color3.fromRGB(240, 190, 50)

local createBox = WorldRoads.createBox
local layStrip = WorldRoads.layStrip

-- A point beside the road, with height measured from the road surface.
local function getPoint(
	road: WorldRoads.Road,
	index: number,
	lateral: number,
	height: number
): Vector3
	return road.Points[index] + road.Sides[index] * lateral + Vector3.yAxis * height
end

local function getForward(road: WorldRoads.Road, index: number): Vector3
	local side = road.Sides[index]
	return Vector3.new(side.Z, 0, -side.X)
end

local function createBeam(
	name: string,
	from: Vector3,
	to: Vector3,
	width: number,
	depth: number,
	color: Color3,
	parent: Instance
): Part
	local along = to - from
	local up = if math.abs(along.Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local beam = createBox(
		name,
		Vector3.new(width, depth, along.Magnitude),
		CFrame.lookAt(from:Lerp(to, 0.5), to, up),
		color
	)
	beam.Material = Enum.Material.Metal
	beam.Parent = parent
	return beam
end

-- A box standing upright, square to the road.
local function createBlock(
	name: string,
	road: WorldRoads.Road,
	index: number,
	center: Vector3,
	size: Vector3,
	color: Color3,
	parent: Instance
): Part
	local block = createBox(name, size, CFrame.lookAlong(center, getForward(road, index)), color)
	block.Material = Enum.Material.Concrete
	block.Parent = parent
	return block
end

local function buildEdges(network: WorldRoads.Network, road: WorldRoads.Road, parent: Instance)
	local design = road.Bridge :: WorldLayout.BridgeDesign
	-- Leaves the junctions, sidewalks and turning circle at each end open.
	local function isOpen(_: number, point: Vector3): boolean
		local turnaround = road.CulDeSac
		if turnaround and (point - turnaround).Magnitude < WorldRoads.CulDeSacRadius + 8 then
			return false
		end
		local clearance, other = WorldRoads.getClearance(network, road, point)
		return not other or other.Class == "Highway" or clearance > other.Walk + 1
	end

	local edge = road.Half + road.Walk + EDGE_WIDTH / 2
	local taper = if design.EndRoadWidth then road.Half - design.EndRoadWidth / 2 else 0
	for _, side in { -1, 1 } do
		layStrip(road, {
			Name = "EdgeBeam",
			Lateral = side * edge,
			Width = EDGE_WIDTH,
			Thickness = DECK_DEPTH - 1,
			Rise = 0.7,
			Color = CONCRETE,
			Material = Enum.Material.Concrete,
			Keep = isOpen,
		}, parent)
		if road.Walk == 0 then
			layStrip(road, {
				Name = "Barrier",
				Lateral = side * (road.Half - 0.75),
				Shift = function(index)
					local progress = 1 - (#road.Points - index) / TAPER_STEPS
					return -side * taper * math.clamp(progress, 0, 1)
				end,
				Width = 1.5,
				Thickness = 5,
				Rise = 3.5,
				Color = CONCRETE,
				Material = Enum.Material.Concrete,
				Keep = isOpen,
			}, parent)
			continue
		end
		for _, rail in
			{
				{ Name = "Parapet", Width = 1.2, Thickness = 3.5, Rise = 4.1 },
				{ Name = "Handrail", Width = 0.7, Thickness = 0.5, Rise = 5.4 },
			}
		do
			layStrip(road, {
				Name = rail.Name,
				Lateral = side * edge,
				Width = rail.Width,
				Thickness = rail.Thickness,
				Rise = rail.Rise,
				Color = if rail.Name == "Parapet" then CONCRETE else DARK_STEEL,
				-- Characters climb a solid rail above a gap like a ladder, and go
				-- over the side.
				CanCollide = rail.Name == "Parapet",
				Keep = isOpen,
			}, parent)
		end
		const POST_STEPS = 4
		for index = 2, #road.Points - 1, POST_STEPS do
			if not isOpen(index, getPoint(road, index, side * edge, 0)) then
				continue
			end
			local center = getPoint(road, index, side * edge, 4.5)
			local size = Vector3.new(0.6, 0.8, 0.6)
			createBlock("RailPost", road, index, center, size, DARK_STEEL, parent).CanCollide =
				false
		end
	end

	layStrip(road, {
		Name = "Girder",
		Lateral = 0,
		Width = (road.Half + road.Walk) * 1.7,
		Thickness = DECK_DEPTH - 3,
		Rise = -3,
		Color = CONCRETE,
		Material = Enum.Material.Concrete,
	}, parent)
end

local function buildMarkings(network: WorldRoads.Network, road: WorldRoads.Road, parent: Instance)
	local design = road.Bridge :: WorldLayout.BridgeDesign
	if design.Style == "Truss" then
		WorldRoads.layDashes(network, road, 0, YELLOW, parent)
		return
	end
	local isExpressway = design.Style == "Arch"
	layStrip(road, {
		Name = "MedianBarrier",
		Lateral = 0,
		Width = if isExpressway then 2 else WorldLayout.MedianWidth,
		Thickness = if isExpressway then 5 else 2.4,
		Rise = if isExpressway then 3.5 else 0.7,
		Color = CONCRETE,
		Material = Enum.Material.Concrete,
		MinSteps = 4,
		Keep = function(_, point)
			local clearance, other = WorldRoads.getClearance(network, road, point)
			return not other or other.Class == "Highway" or clearance > 26
		end,
	}, parent)
	-- The outer lanes end where the far end of the bridge narrows.
	local laneLine = if isExpressway then 14 else 16
	for _, lateral in { -laneLine, laneLine } do
		WorldRoads.layDashes(network, road, lateral, WHITE, parent)
	end
	if isExpressway then
		for _, lateral in { -26, 26 } do
			layStrip(road, {
				Name = "LaneLine",
				Lateral = lateral,
				Width = 0.7,
				Thickness = 0.1,
				Rise = 0.09,
				Color = WHITE,
				IsMarking = true,
				Keep = function(index)
					return index % 8 < 3 and index < #road.Points - TAPER_STEPS - 10
				end,
			}, parent)
		end
	end
end

local function buildLights(road: WorldRoads.Road, parent: Instance)
	local edge = road.Half + road.Walk + EDGE_WIDTH / 2
	local side = 1
	for index = LIGHT_STEPS + 8, #road.Points - LIGHT_STEPS, LIGHT_STEPS do
		side = -side
		local top = getPoint(road, index, side * edge, 27)
		createBeam(
			"LightPole",
			getPoint(road, index, side * edge, 0.5),
			top,
			0.8,
			0.8,
			POLE,
			parent
		)
		local reach = road.Walk + 12
		local lampPoint = getPoint(road, index, side * (edge - reach), 27.6)
		createBeam("LightArm", top, lampPoint, 0.6, 0.6, POLE, parent)
		local lamp = createBlock(
			"Lamp",
			road,
			index,
			lampPoint - Vector3.yAxis * 0.4,
			Vector3.new(4, 0.5, 1.6),
			Color3.fromRGB(255, 236, 200),
			parent
		)
		lamp.Material = Enum.Material.Neon
		lamp.CanCollide = false
		lamp.CastShadow = false
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 130
		light.Range = 50
		light.Brightness = 1.5
		light.Color = Color3.fromRGB(255, 232, 196)
		light.Parent = lamp
	end
end

local function buildSign(
	road: WorldRoads.Road,
	index: number,
	way: number,
	text: string,
	parent: Instance
)
	const CLEARANCE = 20
	local edge = road.Half + road.Walk + EDGE_WIDTH / 2
	for _, side in { -1, 1 } do
		createBeam(
			"SignPost",
			getPoint(road, index, side * edge, 0.5),
			getPoint(road, index, side * edge, CLEARANCE + 6),
			1.4,
			1.4,
			POLE,
			parent
		)
	end
	createBeam(
		"SignBeam",
		getPoint(road, index, -edge, CLEARANCE + 5),
		getPoint(road, index, edge, CLEARANCE + 5),
		1.2,
		1.2,
		POLE,
		parent
	)
	-- Traffic keeps right, so the board hangs over the lanes heading its way.
	local forward = getForward(road, index) * way
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local width = math.min(road.Half - 3, 34)
	local center = road.Points[index]
		+ right * (road.Half / 2)
		+ Vector3.yAxis * (CLEARANCE + 4)
		- forward
	local board = createBox(
		"SignBoard",
		Vector3.new(width, 8, 0.6),
		CFrame.lookAlong(center, -forward),
		SIGN_GREEN
	)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0.6
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.9, 0.7)
	label.Position = UDim2.fromScale(0.05, 0.15)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Parent = gui
	gui.Parent = board
	board.Parent = parent
end

local function buildPier(
	road: WorldRoads.Road,
	index: number,
	field: WorldTerrain.Field,
	parent: Instance
)
	const COLUMN = 9
	local point = road.Points[index]
	local ground = field.GetHeight(point.X, point.Z)
	local capTop = point.Y - DECK_DEPTH
	local capBottom = capTop - 4
	if capBottom - ground < 3 then
		return
	end
	local width = (road.Half + road.Walk) * 1.75
	createBlock(
		"PierCap",
		road,
		index,
		Vector3.new(point.X, capTop - 2, point.Z),
		Vector3.new(width, 4, COLUMN + 3),
		CONCRETE,
		parent
	)
	local bottom = ground - 6
	local spread = width / 2 - COLUMN
	for _, side in { -1, 1 } do
		local base = getPoint(road, index, side * spread, 0)
		createBlock(
			"PierColumn",
			road,
			index,
			Vector3.new(base.X, (capBottom + bottom) / 2, base.Z),
			Vector3.new(COLUMN, capBottom - bottom, COLUMN),
			CONCRETE,
			parent
		)
	end
	if ground < -4 then
		createBlock(
			"PierFooting",
			road,
			index,
			Vector3.new(point.X, 0, point.Z),
			Vector3.new(spread * 2 + COLUMN + 10, 6, COLUMN + 12),
			CONCRETE,
			parent
		)
	end
end

local function buildCableSpan(
	road: WorldRoads.Road,
	first: number,
	last: number,
	field: WorldTerrain.Field,
	parent: Instance
)
	const TOWER_HEIGHT = 150
	const LEG = 8
	const CABLES = 7
	const CABLE_STEPS = 6
	local edge = road.Half + road.Walk + EDGE_WIDTH
	for _, index in { first, last } do
		local point = road.Points[index]
		local bottom = field.GetHeight(point.X, point.Z) - 6
		local top = point.Y + TOWER_HEIGHT
		for _, side in { -1, 1 } do
			local lateral = side * (edge + LEG / 2)
			local base = getPoint(road, index, lateral, 0)
			createBlock(
				"TowerLeg",
				road,
				index,
				Vector3.new(base.X, (top + bottom) / 2, base.Z),
				Vector3.new(LEG, top - bottom, LEG + 4),
				PALE_STEEL,
				parent
			)
			createBlock(
				"TowerFooting",
				road,
				index,
				Vector3.new(base.X, 0, base.Z),
				Vector3.new(LEG + 12, 8, LEG + 18),
				CONCRETE,
				parent
			)
			for _, way in { -1, 1 } do
				for cable = 1, CABLES do
					local anchorIndex = index + way * cable * CABLE_STEPS
					local anchor = getPoint(road, anchorIndex, side * (edge - 0.5), 0.5)
					local drop = 6 + (CABLES - cable) * 10
					local hold = getPoint(road, index, side * (edge + 1), TOWER_HEIGHT - drop)
					createBeam("Cable", anchor, hold, 0.8, 0.8, PALE_STEEL, parent).CanCollide =
						false
				end
			end
		end
		for _, height in { -DECK_DEPTH - 3, 88, TOWER_HEIGHT - 5 } do
			createBlock(
				"TowerCrossbeam",
				road,
				index,
				point + Vector3.yAxis * height,
				Vector3.new(edge * 2, 6, LEG),
				PALE_STEEL,
				parent
			)
		end
	end
end

local function buildArchSpan(road: WorldRoads.Road, first: number, last: number, parent: Instance)
	const SEGMENTS = 16
	const RISE = 92
	const BRACE_CLEARANCE = 34
	local lateral = road.Half + EDGE_WIDTH + 1.5
	local function getArchHeight(node: number): number
		local t = node / SEGMENTS
		return RISE * 4 * t * (1 - t)
	end
	local step = (last - first) / SEGMENTS
	for node = 0, SEGMENTS do
		local index = math.round(first + node * step)
		local height = getArchHeight(node)
		for _, side in { -1, 1 } do
			local point = getPoint(road, index, side * lateral, height)
			if node < SEGMENTS then
				local following = math.round(first + (node + 1) * step)
				local nextPoint = getPoint(road, following, side * lateral, getArchHeight(node + 1))
				-- Runs a little long so the joints between segments close.
				local extra = (nextPoint - point).Unit * 0.6
				createBeam("ArchRib", point - extra, nextPoint + extra, 3, 5, TEAL_STEEL, parent)
			end
			if node > 0 and node < SEGMENTS then
				local foot = getPoint(road, index, side * lateral, -1)
				createBeam("Hanger", foot, point, 0.7, 0.7, PALE_STEEL, parent)
			end
		end
		if height > BRACE_CLEARANCE and node % 2 == 0 then
			createBeam(
				"ArchBrace",
				getPoint(road, index, -lateral, height),
				getPoint(road, index, lateral, height),
				2,
				2.5,
				TEAL_STEEL,
				parent
			)
		end
	end
end

local function buildTrussSpan(road: WorldRoads.Road, first: number, last: number, parent: Instance)
	const PANEL_STEPS = 4
	const HEIGHT = 26
	local lateral = road.Half + road.Walk + EDGE_WIDTH + 0.8
	for _, side in { -1, 1 } do
		createBeam(
			"BottomChord",
			getPoint(road, first, side * lateral, -2),
			getPoint(road, last, side * lateral, -2),
			1.6,
			3,
			DARK_STEEL,
			parent
		)
		createBeam(
			"TopChord",
			getPoint(road, first + PANEL_STEPS, side * lateral, HEIGHT),
			getPoint(road, last - PANEL_STEPS, side * lateral, HEIGHT),
			1.6,
			2,
			DARK_STEEL,
			parent
		)
		local isRising = true
		for index = first, last - PANEL_STEPS, PANEL_STEPS do
			local following = index + PANEL_STEPS
			local from = getPoint(road, index, side * lateral, if isRising then -1 else HEIGHT)
			local to = getPoint(road, following, side * lateral, if isRising then HEIGHT else -1)
			createBeam("Diagonal", from, to, 1.2, 1.4, DARK_STEEL, parent)
			isRising = not isRising
		end
	end
	for index = first + PANEL_STEPS, last - PANEL_STEPS, PANEL_STEPS * 2 do
		createBeam(
			"TrussBrace",
			getPoint(road, index, -lateral, HEIGHT),
			getPoint(road, index, lateral, HEIGHT),
			1.2,
			1.6,
			DARK_STEEL,
			parent
		)
	end
end

local Module = {}

--[[
	Builds everything on a bridge beyond the road surface and sidewalks, which
	WorldRoads lays: edges, railings, markings, lights, signs, and supports.
]]
function Module.build(network: WorldRoads.Network, field: WorldTerrain.Field, parent: Instance)
	for _, road in network.Roads do
		local design = road.Bridge
		if not design then
			continue
		end
		local model = Instance.new("Model")
		model.Name = road.Name
		buildEdges(network, road, model)
		buildMarkings(network, road, model)
		buildLights(road, model)
		buildSign(road, SIGN_STEP, 1, design.StartSign, model)
		buildSign(road, #road.Points - SIGN_STEP, -1, design.EndSign, model)

		local count = #road.Points
		local stepLength = (road.Points[count] - road.Points[1]).Magnitude / (count - 1)
		local middle = math.round((count + 1) / 2)
		local halfSpan = math.round(design.MainSpan / stepLength / 2)
		local first, last = middle - halfSpan, middle + halfSpan
		if design.Style == "CableStayed" then
			buildCableSpan(road, first, last, field, model)
		else
			buildPier(road, first, field, model)
			buildPier(road, last, field, model)
			if design.Style == "Arch" then
				buildArchSpan(road, first, last, model)
			else
				buildTrussSpan(road, first, last, model)
			end
		end
		for index = first - PIER_STEPS, 2, -PIER_STEPS do
			buildPier(road, index, field, model)
		end
		for index = last + PIER_STEPS, count - 1, PIER_STEPS do
			buildPier(road, index, field, model)
		end
		model.Parent = parent
	end
end

return Module

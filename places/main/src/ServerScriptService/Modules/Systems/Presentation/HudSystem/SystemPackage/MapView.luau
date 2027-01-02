--!strict

--[[
	Draws the map from flat shapes seen from straight above, and keeps markers in place
	on it. Client only. One view serves both the minimap and the full map, so the
	shapes exist once.
]]

const MapMath = require("./MapMath")

const ROW_HEIGHT = 24
-- Wide enough to cover the steps that the rows leave along a coast.
const COAST_WIDTH = 44
const SEA_SIZE = 20000
const PARTS_PER_FRAME = 250
-- Shapes are this much smaller than the world. At full size, the camera would be so high that
-- the weather's haze hides the colors.
const SCALE = 1 / 50
const LENS_ANGLE = 30
const HIGHWAY_WIDTH, AVENUE_WIDTH = 70, 50
-- From far away, roads at their real width would be too thin to see.
const ROAD_WIDENING = 1.35
const COLORS = {
	Water = Color3.fromRGB(58, 112, 150),
	Land = Color3.fromRGB(70, 92, 74),
	Sand = Color3.fromRGB(196, 178, 134),
	Rock = Color3.fromRGB(104, 108, 110),
	Road = Color3.fromRGB(206, 210, 214),
	Avenue = Color3.fromRGB(244, 222, 158),
	Highway = Color3.fromRGB(240, 164, 72),
}

type MarkerOptions = {
	-- Shows the marker only while the map is this many studs tall or less, or more.
	MaxSpan: number?,
	MinSpan: number?,
	-- Keeps the marker on the edge when its place is off the map.
	IsAlwaysShown: boolean?,
}
type Marker = { Gui: GuiObject, Position: Vector2, Options: MarkerOptions }

const Module = {}

const MapView = {}
MapView.__index = MapView
export type MapView = typeof(setmetatable(
	{} :: {
		Frame: ViewportFrame,
		View: MapMath.View,
		_Camera: Camera,
		_Markers: { [GuiObject]: Marker? },
	},
	MapView
))

local function drawAsync(data: MapMath.MapData, parent: Instance)
	local made = 0
	local function addPart(size: Vector3, frame: CFrame, color: Color3)
		local part = Instance.new("Part")
		part.Anchored = true
		part.Material = Enum.Material.SmoothPlastic
		part.Color = color
		part.Size = size * SCALE
		part.CFrame = frame.Rotation + frame.Position * SCALE
		part.Parent = parent
		made += 1
		if made % PARTS_PER_FRAME == 0 then
			task.wait()
		end
	end
	local function addLine(line: { number }, width: number, height: number, color: Color3)
		for index = 2, #line - 3, 2 do
			local from = Vector3.new(line[index], height, line[index + 1])
			local to = Vector3.new(line[index + 2], height, line[index + 3])
			local length = (to - from).Magnitude
			if length > 0.1 then
				-- The extra width of length closes the gaps at corners.
				local size = Vector3.new(width, 1, length + width * 0.8)
				addPart(size, CFrame.lookAt((from + to) / 2, to), color)
			end
		end
	end

	-- The sea is drawn too, because the background's color comes out a little different.
	addPart(Vector3.new(SEA_SIZE, 1, SEA_SIZE), CFrame.new(0, -2, 0), COLORS.Water)
	for index, land in data.Land do
		local lowest, highest = math.huge, -math.huge
		for point = 3, #land, 2 do
			lowest = math.min(lowest, land[point])
			highest = math.max(highest, land[point])
		end
		for z = lowest + ROW_HEIGHT / 2, highest, ROW_HEIGHT do
			local crossings = MapMath.getCrossings(land, z)
			for crossing = 1, #crossings - 1, 2 do
				local west, east = crossings[crossing], crossings[crossing + 1]
				local size = Vector3.new(east - west, 1, ROW_HEIGHT)
				addPart(size, CFrame.new((west + east) / 2, 0, z), COLORS.Land)
			end
		end
		local hasSand = data.Land[index][1] > 0
		addLine(land, COAST_WIDTH, 2, if hasSand then COLORS.Sand else COLORS.Rock)
	end
	for _, water in data.Water do
		addLine(water, water[1], 4, COLORS.Water)
	end
	for _, road in data.Roads do
		local width = road[1]
		local height, color = 6, COLORS.Road
		if width >= HIGHWAY_WIDTH then
			height, color = 10, COLORS.Highway
		elseif width >= AVENUE_WIDTH then
			height, color = 8, COLORS.Avenue
		end
		addLine(road, width * ROAD_WIDENING, height, color)
	end
end

-- Makes a map that fills its parent. The shapes appear over the next second.
function Module.new(data: MapMath.MapData): MapView
	local frame = Instance.new("ViewportFrame")
	frame.Name = "Map"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = COLORS.Water
	frame.ClipsDescendants = true
	-- Even light from everywhere, so that colors come out exactly as set.
	frame.Ambient = Color3.new(1, 1, 1)
	frame.LightColor = Color3.new()
	local corner = Instance.new("UICorner")
	corner.Parent = frame
	local camera = Instance.new("Camera")
	camera.FieldOfView = LENS_ANGLE
	camera.Parent = frame
	frame.CurrentCamera = camera
	local shapes = Instance.new("Model")
	shapes.Parent = frame
	task.spawn(drawAsync, data, shapes)
	return setmetatable({
		Frame = frame,
		View = { Center = Vector2.zero, Span = 1000, Aspect = 1, Heading = 0 },
		_Camera = camera,
		_Markers = {},
	}, MapView) :: any
end

--[[
	Shows an area: its center, how many studs tall it is, and which way is up, in
	radians clockwise from north.
]]
function MapView.Show(self: MapView, center: Vector2, span: number, heading: number)
	local size = self.Frame.AbsoluteSize
	local aspect = if size.Y > 0 then size.X / size.Y else 1
	self.View = { Center = center, Span = span, Aspect = aspect, Heading = heading }
	local height = span / 2 / math.tan(math.rad(LENS_ANGLE / 2))
	local up = Vector3.new(math.sin(heading), 0, -math.cos(heading))
	local eye = Vector3.new(center.X, height, center.Y) * SCALE
	self._Camera.CFrame = CFrame.lookAt(eye, eye - Vector3.yAxis, up)
	for _, marker in self._Markers do
		self:_Place(marker :: Marker)
	end
end

-- Puts a marker at a world position, or moves the one that is already there.
function MapView.SetMarker(
	self: MapView,
	gui: GuiObject,
	position: Vector2,
	options: MarkerOptions?
)
	local marker = { Gui = gui, Position = position, Options = options or {} }
	self._Markers[gui] = marker
	self:_Place(marker)
	gui.Parent = self.Frame
end

function MapView.RemoveMarker(self: MapView, gui: GuiObject)
	self._Markers[gui] = nil
	gui.Parent = nil
end

function MapView._Place(self: MapView, marker: Marker)
	local options, span = marker.Options, self.View.Span
	local point = MapMath.toScreen(self.View, marker.Position)
	if options.IsAlwaysShown then
		point = MapMath.clampToEdge(point, 0.07)
	end
	local isShown = span <= (options.MaxSpan or math.huge)
		and span > (options.MinSpan or 0)
		and point == point:Max(Vector2.zero):Min(Vector2.one)
	marker.Gui.Visible = isShown
	if isShown then
		marker.Gui.Position = UDim2.fromScale(point.X, point.Y)
	end
end

return Module

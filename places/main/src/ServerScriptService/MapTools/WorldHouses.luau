--!strict

--[[
	Houses for the suburbs. A design is a list of volumes (a main block, wings, a
	garage) that share one set of walls, windows, and roofs. The volume marked
	IsRoom is hollow, with a door a player can walk through.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")

type Site = WorldArchitecture.Site
export type Tier = "Affordable" | "Middle" | "Luxury"
type RoofShape = "Gable" | "GableFront" | "Hip" | "Flat"
export type Volume = {
	X: number,
	Z: number,
	Width: number,
	Depth: number,
	Floors: number,
	Roof: RoofShape,
	Bottom: number?,
	IsRoom: boolean?,
	Doors: { number }?,
	HasGarage: boolean?,
	Wall: Paint?,
	HasBigWindows: boolean?,
}
type Paint = { Color: Color3, Material: Enum.Material }
export type Look = {
	Wall: Paint,
	Accent: Paint,
	Roof: Paint,
	Trim: Color3,
	Door: Color3,
	HasShutters: boolean,
	Pitch: number,
}
type Design = (site: Site, look: Look, random: Random) -> { Volume }
export type House = { Style: string, GarageX: number, DoorX: number }

const FLOOR_HEIGHT = 12
const DOOR_WIDTH, DOOR_HEIGHT = 6, 8.6
const OVERHANG = 1.5

const WHITE = Color3.fromRGB(242, 240, 234)
const DARK_METAL = Color3.fromRGB(52, 56, 60)
const GLASS = Color3.fromRGB(86, 116, 134)
const WARM_GLASS = Color3.fromRGB(255, 228, 176)
const CONCRETE = Color3.fromRGB(196, 190, 180)
const WOOD = Color3.fromRGB(140, 98, 64)

const SIDING = Enum.Material.WoodPlanks
const STUCCO = Enum.Material.Concrete
const BRICK = Enum.Material.Brick
const SHINGLES = Enum.Material.RoofShingles
const TILES = Enum.Material.ClayRoofTiles

const PASTELS = {
	Color3.fromRGB(246, 214, 160),
	Color3.fromRGB(176, 214, 206),
	Color3.fromRGB(240, 184, 168),
	Color3.fromRGB(198, 214, 236),
	Color3.fromRGB(238, 232, 214),
	Color3.fromRGB(206, 222, 176),
	Color3.fromRGB(230, 200, 214),
}
const NEUTRALS = {
	Color3.fromRGB(226, 218, 202),
	Color3.fromRGB(150, 168, 178),
	Color3.fromRGB(206, 196, 172),
	Color3.fromRGB(134, 150, 134),
	Color3.fromRGB(236, 234, 228),
	Color3.fromRGB(186, 164, 142),
	Color3.fromRGB(108, 124, 140),
}
const STUCCOS = {
	Color3.fromRGB(244, 236, 220),
	Color3.fromRGB(236, 206, 166),
	Color3.fromRGB(240, 220, 196),
	Color3.fromRGB(228, 190, 160),
}
const BRICKS = {
	Color3.fromRGB(156, 88, 70),
	Color3.fromRGB(176, 132, 104),
	Color3.fromRGB(120, 78, 68),
}
const ROOFS = {
	Color3.fromRGB(86, 80, 78),
	Color3.fromRGB(110, 84, 68),
	Color3.fromRGB(70, 82, 92),
	Color3.fromRGB(122, 108, 94),
}
const CLAYS = {
	Color3.fromRGB(184, 98, 66),
	Color3.fromRGB(166, 84, 60),
	Color3.fromRGB(198, 120, 82),
}
const DOORS = {
	Color3.fromRGB(150, 40, 44),
	Color3.fromRGB(34, 84, 110),
	Color3.fromRGB(52, 96, 72),
	Color3.fromRGB(214, 158, 54),
	Color3.fromRGB(96, 62, 42),
	Color3.fromRGB(40, 44, 50),
}

local box = WorldArchitecture.box
local cylinder = WorldArchitecture.cylinder

local function pick<T>(random: Random, list: { T }): T
	return list[random:NextInteger(1, #list)]
end

local function getDoors(volume: Volume): { number }
	return volume.Doors or {}
end

local function decorate(part: BasePart)
	part.CanCollide = false
	part.CanTouch = false
	part.CastShadow = false
end

local function addRoofPart(
	site: Site,
	className: "WedgePart" | "CornerWedgePart",
	size: Vector3,
	cframe: CFrame,
	paint: Paint
)
	local part = Instance.new(className) :: BasePart
	part.Name = "Roof"
	part.Anchored = true
	part.Size = size
	part.CFrame = site.Frame * cframe
	part.Color = paint.Color
	part.Material = paint.Material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = site.Model
end

-- The ridge runs along the frame's X.
local function buildGable(
	site: Site,
	frame: CFrame,
	width: number,
	depth: number,
	look: Look,
	wall: Paint
)
	const THICKNESS = 0.8
	local rise = depth / 2 * look.Pitch
	local angle = math.atan(look.Pitch)
	local reach = depth / 2 + OVERHANG
	for _, side in { -1, 1 } do
		local turn = CFrame.Angles(0, if side == 1 then math.pi else 0, 0)
		addRoofPart(
			site,
			"WedgePart",
			Vector3.new(width - 0.1, rise, depth / 2),
			frame * CFrame.new(0, rise / 2, side * depth / 4) * turn,
			wall
		)
		local slab = box(
			site,
			"Roof",
			Vector3.zero,
			Vector3.new(width + OVERHANG * 2, THICKNESS, reach / math.cos(angle) + 0.3),
			look.Roof.Color,
			look.Roof.Material
		)
		local middle = Vector3.new(0, rise - reach * look.Pitch / 2, side * reach / 2)
		slab.CFrame = site.Frame
			* frame
			* CFrame.new(middle)
			* CFrame.Angles(side * angle, 0, 0)
			* CFrame.new(0, THICKNESS / 2, 0)
	end
end

local function buildHip(site: Site, frame: CFrame, width: number, depth: number, look: Look)
	-- Quarter turns that bring a corner wedge's peak to each side of its square.
	const QUARTERS = {
		{ X = 1, Z = -1, Turn = 0 },
		{ X = -1, Z = -1, Turn = 1 },
		{ X = -1, Z = 1, Turn = 2 },
		{ X = 1, Z = 1, Turn = 3 },
	}
	if depth > width then
		frame *= CFrame.Angles(0, math.pi / 2, 0)
		width, depth = depth, width
	end
	const EAVE = 0.7
	local fullWidth, fullDepth = width + OVERHANG * 2, depth + OVERHANG * 2
	local eave = box(site, "Eave", Vector3.zero, Vector3.new(fullWidth, EAVE, fullDepth), look.Trim)
	eave.CFrame = site.Frame * frame * CFrame.new(0, EAVE / 2, 0)
	local run = fullDepth / 2
	local rise = run * look.Pitch
	local ridge = fullWidth - fullDepth
	if ridge > 0.2 then
		for _, side in { -1, 1 } do
			local turn = CFrame.Angles(0, if side == 1 then math.pi else 0, 0)
			addRoofPart(
				site,
				"WedgePart",
				Vector3.new(ridge, rise, run),
				frame * CFrame.new(0, EAVE + rise / 2, side * run / 2) * turn,
				look.Roof
			)
		end
	end
	for _, quarter in QUARTERS do
		-- The peak points at the ridge, so the square lies on its far side.
		local center = Vector3.new(
			-quarter.X * (math.max(ridge, 0) / 2 + run / 2),
			EAVE + rise / 2,
			-quarter.Z * run / 2
		)
		addRoofPart(
			site,
			"CornerWedgePart",
			Vector3.new(run, rise, run),
			frame * CFrame.new(center) * CFrame.Angles(0, quarter.Turn * math.pi / 2, 0),
			look.Roof
		)
	end
end

local function buildFlatRoof(site: Site, frame: CFrame, width: number, depth: number, look: Look)
	local slab =
		box(site, "Roof", Vector3.zero, Vector3.new(width + 3, 1.4, depth + 3), look.Trim, STUCCO)
	slab.CFrame = site.Frame * frame * CFrame.new(0, 0.7, 0)
	local gravel = box(
		site,
		"RoofTop",
		Vector3.zero,
		Vector3.new(width + 1, 0.2, depth + 1),
		Color3.fromRGB(170, 168, 162),
		Enum.Material.Pebble
	)
	gravel.CFrame = site.Frame * frame * CFrame.new(0, 1.5, 0)
end

local function buildWindow(
	site: Site,
	cframe: CFrame,
	width: number,
	height: number,
	look: Look,
	hasShutters: boolean,
	isLit: boolean
)
	local at = site.Frame * cframe
	local frame =
		box(site, "WindowFrame", Vector3.zero, Vector3.new(width + 1, height + 1, 0.4), look.Trim)
	frame.CFrame = at
	local pane = box(
		site,
		"Window",
		Vector3.zero,
		Vector3.new(width, height, 0.6),
		if isLit then GLASS:Lerp(WARM_GLASS, 0.5) else GLASS,
		Enum.Material.Glass
	)
	pane.Reflectance = 0.12
	pane.CFrame = at
	decorate(pane)
	local bar = box(site, "WindowBar", Vector3.zero, Vector3.new(0.3, height, 0.7), look.Trim)
	bar.CFrame = at
	decorate(bar)
	if hasShutters then
		for _, side in { -1, 1 } do
			local shutter = box(
				site,
				"Shutter",
				Vector3.zero,
				Vector3.new(width * 0.4, height + 0.6, 0.5),
				look.Door,
				SIDING
			)
			shutter.CFrame = at * CFrame.new(side * (width * 0.7 + 0.6), 0, 0)
			decorate(shutter)
		end
	end
end

local function isInsideAnother(volumes: { Volume }, own: Volume, point: Vector3): boolean
	for _, volume in volumes do
		if volume == own then
			continue
		end
		local bottom = volume.Bottom or 0
		if
			math.abs(point.X - volume.X) < volume.Width / 2 + 2
			and math.abs(point.Z - volume.Z) < volume.Depth / 2 + 2
			and point.Y > bottom - 1
			and point.Y < bottom + volume.Floors * FLOOR_HEIGHT
		then
			return true
		end
	end
	return false
end

local function buildWindows(
	site: Site,
	volumes: { Volume },
	volume: Volume,
	look: Look,
	random: Random
)
	local isBig = volume.HasBigWindows == true
	local windowWidth = if isBig then 9 else 4.4
	local windowHeight = if isBig then 8 else 5.6
	local halfWidth, halfDepth = volume.Width / 2, volume.Depth / 2
	local faces = {
		{ Length = volume.Width, Out = halfDepth, Turn = 0, Spacing = if isBig then 11 else 10 },
		{ Length = volume.Width, Out = halfDepth, Turn = 2, Spacing = 15 },
		{ Length = volume.Depth, Out = halfWidth, Turn = 1, Spacing = 16 },
		{ Length = volume.Depth, Out = halfWidth, Turn = 3, Spacing = 16 },
	}
	local middle = CFrame.new(volume.X, volume.Bottom or 0, volume.Z)
	for floor = 1, volume.Floors do
		local y = (floor - 1) * FLOOR_HEIGHT + (if isBig then 5.6 else 6)
		for _, face in faces do
			local isFront = face.Turn == 0
			if isFront and volume.HasGarage and floor == 1 then
				continue
			end
			local count = math.max(math.floor((face.Length - 3) / face.Spacing), 1)
			for index = 1, count do
				local along = ((index - 0.5) / count - 0.5) * (face.Length - 2)
				local isAtDoor = false
				for _, door in getDoors(volume) do
					if isFront and floor == 1 then
						isAtDoor = isAtDoor
							or math.abs(along - door) < (DOOR_WIDTH + windowWidth) / 2 + 1
					end
				end
				local cframe = middle
					* CFrame.Angles(0, face.Turn * math.pi / 2, 0)
					* CFrame.new(along, y, -face.Out)
				local outside = (cframe * CFrame.new(0, 0, -1)).Position
				if isAtDoor or isInsideAnother(volumes, volume, outside) then
					continue
				end
				local isLit = random:NextNumber() < 0.25
				local hasShutters = look.HasShutters and isFront and not isBig
				buildWindow(site, cframe, windowWidth, windowHeight, look, hasShutters, isLit)
			end
		end
	end
end

-- The hollow ground floor: walls with a gap for each door, a floor, and a light.
local function buildRoom(site: Site, volume: Volume, look: Look, wall: Paint)
	const THICKNESS = 1
	const INSIDE = Color3.fromRGB(236, 230, 218)
	local width, depth = volume.Width, volume.Depth
	local x, z = volume.X, volume.Z
	local middle = FLOOR_HEIGHT / 2
	local function wallPiece(center: Vector3, size: Vector3)
		box(site, "Wall", center + Vector3.new(x, 0, z), size, wall.Color, wall.Material)
	end
	wallPiece(
		Vector3.new(0, middle, depth / 2 - THICKNESS / 2),
		Vector3.new(width, FLOOR_HEIGHT, THICKNESS)
	)
	for _, side in { -1, 1 } do
		wallPiece(
			Vector3.new(side * (width - THICKNESS) / 2, middle, 0),
			Vector3.new(THICKNESS, FLOOR_HEIGHT, depth - THICKNESS * 2)
		)
	end

	local front = -depth / 2 + THICKNESS / 2
	local from = -width / 2
	for _, door in getDoors(volume) do
		local left, right = door - DOOR_WIDTH / 2, door + DOOR_WIDTH / 2
		wallPiece(
			Vector3.new((from + left) / 2, middle, front),
			Vector3.new(left - from, FLOOR_HEIGHT, THICKNESS)
		)
		wallPiece(
			Vector3.new(door, (DOOR_HEIGHT + FLOOR_HEIGHT) / 2, front),
			Vector3.new(DOOR_WIDTH, FLOOR_HEIGHT - DOOR_HEIGHT, THICKNESS)
		)
		from = right

		-- The door stands open against the inside wall.
		local hinge = Vector3.new(x + left + 0.3, DOOR_HEIGHT / 2, z + front + 0.4)
		local leaf = box(
			site,
			"Door",
			Vector3.zero,
			Vector3.new(DOOR_WIDTH - 0.6, DOOR_HEIGHT - 0.2, 0.4),
			look.Door,
			Enum.Material.Wood
		)
		leaf.CFrame = site.Frame
			* CFrame.new(hinge)
			* CFrame.Angles(0, -math.rad(100), 0)
			* CFrame.new(DOOR_WIDTH / 2 - 0.3, 0, 0)
		decorate(leaf)
		for _, side in { -1, 1 } do
			local jamb = Vector3.new(
				x + door + side * (DOOR_WIDTH / 2 + 0.4),
				DOOR_HEIGHT / 2 + 0.2,
				z - depth / 2 - 0.1
			)
			decorate(
				box(site, "DoorTrim", jamb, Vector3.new(0.8, DOOR_HEIGHT + 0.4, 0.5), look.Trim)
			)
		end
		local lintel = Vector3.new(x + door, DOOR_HEIGHT + 0.6, z - depth / 2 - 0.1)
		decorate(box(site, "DoorTrim", lintel, Vector3.new(DOOR_WIDTH + 2.4, 1, 0.6), look.Trim))
		local lamp = Vector3.new(x + door + DOOR_WIDTH / 2 + 1.8, 7.4, z - depth / 2 - 0.4)
		local glow =
			box(site, "DoorLamp", lamp, Vector3.new(0.7, 1.2, 0.7), WARM_GLASS, Enum.Material.Neon)
		decorate(glow)
	end
	wallPiece(
		Vector3.new((from + width / 2) / 2, middle, front),
		Vector3.new(width / 2 - from, FLOOR_HEIGHT, THICKNESS)
	)

	local inner = Vector3.new(width - THICKNESS * 2, 0.2, depth - THICKNESS * 2)
	WorldArchitecture.recordRoom(
		site,
		Vector3.new(x, 0, z),
		inner + Vector3.yAxis * (FLOOR_HEIGHT - 0.8),
		getDoors(volume)[1]
	)
	box(site, "RoomFloor", Vector3.new(x, 0.06, z), inner, WOOD, SIDING)
	box(site, "Ceiling", Vector3.new(x, FLOOR_HEIGHT - 0.4, z), inner + Vector3.yAxis * 0.4, INSIDE)
	local lamp = box(
		site,
		"RoomLight",
		Vector3.new(x, FLOOR_HEIGHT - 0.8, z),
		Vector3.new(4, 0.3, 4),
		Color3.fromRGB(255, 244, 222),
		Enum.Material.Neon
	)
	decorate(lamp)
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Bottom
	light.Range = 26
	light.Angle = 160
	light.Brightness = 0.7
	light.Parent = lamp
end

local function buildGarageDoor(site: Site, volume: Volume, look: Look)
	const HEIGHT = 9
	local width = volume.Width - 4
	local front = volume.Z - volume.Depth / 2
	local center = Vector3.new(volume.X, HEIGHT / 2, front - 0.1)
	box(site, "GarageTrim", center, Vector3.new(width + 1.6, HEIGHT + 1.2, 0.5), look.Trim)
	box(
		site,
		"GarageDoor",
		center - Vector3.zAxis * 0.1,
		Vector3.new(width, HEIGHT, 0.6),
		WHITE:Lerp(look.Wall.Color, 0.25),
		Enum.Material.Metal
	)
	for line = 1, 3 do
		local seam = Vector3.new(volume.X, HEIGHT * line / 4, front - 0.45)
		decorate(box(site, "GarageSeam", seam, Vector3.new(width, 0.2, 0.1), DARK_METAL))
	end
end

local function buildVolume(
	site: Site,
	volumes: { Volume },
	volume: Volume,
	look: Look,
	random: Random
)
	local wall = volume.Wall or look.Wall
	local bottom = volume.Bottom or 0
	local top = bottom + volume.Floors * FLOOR_HEIGHT
	local solidFrom = bottom
	if volume.IsRoom then
		buildRoom(site, volume, look, wall)
		solidFrom = bottom + FLOOR_HEIGHT
	end
	if top > solidFrom then
		box(
			site,
			"Wall",
			Vector3.new(volume.X, (solidFrom + top) / 2, volume.Z),
			Vector3.new(volume.Width, top - solidFrom, volume.Depth),
			wall.Color,
			wall.Material
		)
	end
	buildWindows(site, volumes, volume, look, random)
	if volume.HasGarage then
		buildGarageDoor(site, volume, look)
	end
	if volume.Floors > 1 and volume.Roof ~= "Flat" then
		const BAND = 0.8
		local center = Vector3.new(volume.X, bottom + FLOOR_HEIGHT, volume.Z)
		local size = Vector3.new(volume.Width + 0.5, BAND, volume.Depth + 0.5)
		decorate(box(site, "FloorBand", center, size, look.Trim))
	end

	local frame = CFrame.new(volume.X, top, volume.Z)
	if volume.Roof == "Gable" then
		buildGable(site, frame, volume.Width, volume.Depth, look, wall)
	elseif volume.Roof == "GableFront" then
		local turned = frame * CFrame.Angles(0, math.pi / 2, 0)
		buildGable(site, turned, volume.Depth, volume.Width, look, wall)
	elseif volume.Roof == "Hip" then
		buildHip(site, frame, volume.Width, volume.Depth, look)
	else
		buildFlatRoof(site, frame, volume.Width, volume.Depth, look)
	end
end

-- A roofed porch in front of a wall, on posts a player can walk between.
local function buildPorch(
	site: Site,
	x: number,
	wallZ: number,
	width: number,
	depth: number,
	look: Look,
	postWidth: number
)
	const HEIGHT = 10.4
	local z = wallZ - depth / 2
	box(site, "PorchFloor", Vector3.new(x, -0.4, z), Vector3.new(width, 1, depth), CONCRETE, STUCCO)
	local roof = box(
		site,
		"PorchRoof",
		Vector3.new(x, HEIGHT + 0.9, z - 0.4),
		Vector3.new(width + 1.6, 0.6, depth + 1.4),
		look.Roof.Color,
		look.Roof.Material
	)
	roof.CFrame *= CFrame.Angles(-math.rad(9), 0, 0)
	local beam = Vector3.new(x, HEIGHT - 0.4, wallZ - depth + 0.7)
	box(site, "PorchBeam", beam, Vector3.new(width, 1, 0.9), look.Trim)
	local bays = math.max(math.round(width / 11), 1)
	-- An odd number of bays leaves the middle open, where the door usually is.
	if bays % 2 == 0 then
		bays -= 1
	end
	for index = 0, bays do
		local postX = x - width / 2 + 0.8 + (width - 1.6) * index / bays
		local post = Vector3.new(postX, HEIGHT / 2 - 0.4, wallZ - depth + 0.7)
		box(site, "PorchPost", post, Vector3.new(postWidth, HEIGHT - 0.8, postWidth), look.Trim)
	end
end

local function buildRailing(site: Site, from: Vector3, to: Vector3, color: Color3)
	local length = (to - from).Magnitude
	for _, y in { 0.6, 3 } do
		local rail = box(site, "Railing", Vector3.zero, Vector3.new(0.3, 0.3, length), color)
		rail.CFrame = site.Frame * CFrame.lookAt(from:Lerp(to, 0.5), to) * CFrame.new(0, y, 0)
	end
	local count = math.max(math.round(length / 4), 1)
	for index = 0, count do
		local post = from:Lerp(to, index / count) + Vector3.yAxis * 1.6
		box(site, "RailPost", post, Vector3.new(0.3, 3, 0.3), color)
	end
end

local function buildChimney(site: Site, x: number, z: number, top: number)
	local color = BRICKS[1]
	box(site, "Chimney", Vector3.new(x, top / 2, z), Vector3.new(4, top, 3), color, BRICK)
	box(site, "ChimneyCap", Vector3.new(x, top + 0.3, z), Vector3.new(4.8, 0.6, 3.8), CONCRETE)
end

local function createLook(
	random: Random,
	walls: { Color3 },
	material: Enum.Material,
	roofs: { Color3 },
	roofMaterial: Enum.Material
): Look
	return {
		Wall = { Color = pick(random, walls), Material = material },
		Accent = { Color = pick(random, BRICKS), Material = BRICK },
		Roof = { Color = pick(random, roofs), Material = roofMaterial },
		Trim = WHITE,
		Door = pick(random, DOORS),
		HasShutters = random:NextNumber() < 0.5,
		Pitch = 0.5,
	}
end

type Entry = { Style: string, Look: (random: Random) -> Look, Design: Design }

local function sidingLook(colors: { Color3 }): (random: Random) -> Look
	return function(random)
		return createLook(random, colors, SIDING, ROOFS, SHINGLES)
	end
end

local function buildBungalow(site: Site, look: Look, _: Random): { Volume }
	const PORCH = 7
	local width, depth = site.Width, site.Depth
	buildPorch(site, 0, -depth / 2 + PORCH, width, PORCH, look, 0.8)
	return {
		{
			X = 0,
			Z = PORCH / 2,
			Width = width,
			Depth = depth - PORCH,
			Floors = 1,
			Roof = "Gable",
			IsRoom = true,
			Doors = { width * 0.2 },
		},
	}
end

local function buildCottage(site: Site, look: Look, random: Random): { Volume }
	const PORCH = 6
	local width, depth = site.Width, site.Depth
	local door = width * 0.24
	buildPorch(site, door, -depth / 2 + PORCH, width * 0.5, PORCH, look, 0.8)
	if random:NextNumber() < 0.5 then
		buildChimney(site, -width / 2 - 1, depth * 0.15, 20)
	end
	return {
		{
			X = 0,
			Z = PORCH / 2,
			Width = width,
			Depth = depth - PORCH,
			Floors = 1,
			Roof = "GableFront",
			IsRoom = true,
			Doors = { door },
		},
	}
end

local function createDuplexLook(random: Random): Look
	local look = createLook(random, STUCCOS, STUCCO, ROOFS, SHINGLES)
	look.HasShutters = true
	look.Pitch = 0.4
	return look
end

local function buildDuplex(site: Site, look: Look, _: Random): { Volume }
	const PORCH = 5
	local width, depth = site.Width, site.Depth
	for _, side in { -1, 1 } do
		local x = side * width * 0.25
		buildPorch(site, x, -depth / 2 + PORCH, 10, PORCH, look, 0.7)
	end
	-- The two homes share this wall.
	box(
		site,
		"PartyWall",
		Vector3.new(0, FLOOR_HEIGHT / 2, PORCH / 2),
		Vector3.new(0.8, FLOOR_HEIGHT - 0.6, depth - PORCH - 2),
		WHITE
	)
	return {
		{
			X = 0,
			Z = PORCH / 2,
			Width = width,
			Depth = depth - PORCH,
			Floors = 2,
			Roof = "Hip",
			IsRoom = true,
			Doors = { -width * 0.25, width * 0.25 },
		},
	}
end

local function createRanchLook(random: Random): Look
	local look = createLook(random, BRICKS, BRICK, ROOFS, SHINGLES)
	look.Pitch = 0.42
	return look
end

local function buildRanch(site: Site, look: Look, _: Random): { Volume }
	const GARAGE, SETBACK = 17, 6
	local width, depth = site.Width, site.Depth
	local main = width - GARAGE
	buildPorch(site, GARAGE / 2, -depth / 2 + SETBACK, main * 0.5, 5, look, 0.8)
	return {
		{
			X = GARAGE / 2,
			Z = SETBACK / 2,
			Width = main,
			Depth = depth - SETBACK,
			Floors = 1,
			Roof = "Hip",
			IsRoom = true,
			Doors = { 0 },
		},
		{
			X = -main / 2,
			Z = -2,
			Width = GARAGE,
			Depth = depth - 4,
			Floors = 1,
			Roof = "GableFront",
			HasGarage = true,
		},
	}
end

local function createColonialLook(random: Random): Look
	local look = createLook(random, NEUTRALS, SIDING, ROOFS, SHINGLES)
	look.HasShutters = true
	return look
end

local function buildColonial(site: Site, look: Look, _: Random): { Volume }
	const GARAGE, SETBACK = 17, 6
	local width, depth = site.Width, site.Depth
	local main = width - GARAGE
	buildPorch(site, GARAGE / 2, -depth / 2 + SETBACK, 12, 6, look, 1)
	buildChimney(site, width / 2 + 1, SETBACK, 33)
	return {
		{
			X = GARAGE / 2,
			Z = SETBACK / 2,
			Width = main,
			Depth = depth - SETBACK,
			Floors = 2,
			Roof = "Gable",
			IsRoom = true,
			Doors = { 0 },
		},
		{
			X = -main / 2,
			Z = 0,
			Width = GARAGE,
			Depth = depth - 6,
			Floors = 1,
			Roof = "Gable",
			HasGarage = true,
		},
	}
end

local function buildCraftsman(site: Site, look: Look, _: Random): { Volume }
	const GARAGE, PORCH = 16, 8
	local width, depth = site.Width, site.Depth
	local main = width - GARAGE
	local wallZ = -depth / 2 + PORCH
	buildPorch(site, GARAGE / 2, wallZ, main, PORCH, look, 1.5)
	return {
		{
			X = GARAGE / 2,
			Z = PORCH / 2,
			Width = main,
			Depth = depth - PORCH,
			Floors = 1,
			Roof = "Gable",
			IsRoom = true,
			Doors = { 0 },
			Wall = look.Wall,
		},
		-- A dormer breaking through the main roof.
		{
			X = GARAGE / 2,
			Z = wallZ + 7,
			Width = main * 0.45,
			Depth = 9,
			Floors = 1,
			Bottom = FLOOR_HEIGHT - 3,
			Roof = "GableFront",
		},
		{
			X = -main / 2,
			Z = PORCH / 2 + 1,
			Width = GARAGE,
			Depth = depth - PORCH - 2,
			Floors = 1,
			Roof = "GableFront",
			HasGarage = true,
			Wall = look.Accent,
		},
	}
end

local function createGulfStuccoLook(random: Random): Look
	local look = createLook(random, STUCCOS, STUCCO, CLAYS, TILES)
	look.HasShutters = false
	look.Pitch = 0.38
	return look
end

local function buildGulfStucco(site: Site, look: Look, _: Random): { Volume }
	const GARAGE, SETBACK = 18, 5
	local width, depth = site.Width, site.Depth
	local main = width - GARAGE
	buildPorch(site, GARAGE / 2 - main * 0.25, -depth / 2 + SETBACK, 11, 5, look, 1.4)
	return {
		{
			X = GARAGE / 2,
			Z = SETBACK / 2,
			Width = main,
			Depth = depth - SETBACK,
			Floors = 1,
			Roof = "Hip",
			IsRoom = true,
			Doors = { -main * 0.25 },
		},
		{
			X = -main / 2,
			Z = -1,
			Width = GARAGE,
			Depth = depth - 2,
			Floors = 2,
			Roof = "Hip",
			HasGarage = true,
		},
	}
end

local function createVillaLook(random: Random): Look
	local look = createLook(random, STUCCOS, STUCCO, CLAYS, TILES)
	look.HasShutters = false
	look.Pitch = 0.36
	return look
end

local function buildVilla(site: Site, look: Look, _: Random): { Volume }
	const TOWER, GARAGE, SETBACK = 17, 24, 8
	local width, depth = site.Width, site.Depth
	local main = width - GARAGE
	local mainX = GARAGE / 2
	local wallZ = -depth / 2 + SETBACK
	buildPorch(site, mainX - TOWER / 2, wallZ, main - TOWER, SETBACK, look, 1.8)
	local rail = FLOOR_HEIGHT - 0.2
	buildRailing(
		site,
		Vector3.new(mainX - main / 2 + 1, rail, wallZ - SETBACK + 1),
		Vector3.new(mainX + main / 2 - TOWER - 1, rail, wallZ - SETBACK + 1),
		DARK_METAL
	)
	return {
		{
			X = mainX,
			Z = SETBACK / 2,
			Width = main,
			Depth = depth - SETBACK,
			Floors = 2,
			Roof = "Hip",
			IsRoom = true,
			Doors = { -TOWER / 2 },
		},
		{
			X = width / 2 - TOWER / 2 + 1,
			Z = wallZ + TOWER / 2 - 4,
			Width = TOWER,
			Depth = TOWER,
			Floors = 3,
			Roof = "Hip",
		},
		{
			X = -main / 2,
			Z = -3,
			Width = GARAGE,
			Depth = depth - 6,
			Floors = 1,
			Roof = "Hip",
			HasGarage = true,
		},
	}
end

local function createModernLook(random: Random): Look
	return {
		Wall = { Color = WHITE, Material = STUCCO },
		Accent = {
			Color = pick(random, { WOOD, DARK_METAL, Color3.fromRGB(150, 140, 126) }),
			Material = SIDING,
		},
		Roof = { Color = DARK_METAL, Material = Enum.Material.Metal },
		Trim = if random:NextNumber() < 0.5 then DARK_METAL else WHITE,
		Door = WOOD,
		HasShutters = false,
		Pitch = 0.2,
	}
end

local function buildModern(site: Site, look: Look, _: Random): { Volume }
	const GARAGE, SETBACK = 24, 7
	local width, depth = site.Width, site.Depth
	local main = width - GARAGE
	local wallZ = -depth / 2 + SETBACK
	-- The upper floor reaches out over the entrance on two slim posts.
	for _, side in { -1, 1 } do
		local post = Vector3.new(GARAGE / 2 + side * main * 0.3, FLOOR_HEIGHT / 2, wallZ - 5.5)
		box(site, "PorchPost", post, Vector3.new(0.8, FLOOR_HEIGHT, 0.8), DARK_METAL)
	end
	box(
		site,
		"PorchFloor",
		Vector3.new(GARAGE / 2, -0.4, wallZ - 3.5),
		Vector3.new(main, 1, 7),
		CONCRETE,
		STUCCO
	)
	local fin = Vector3.new(GARAGE / 2 - main / 2 + 1, 15, wallZ - 3)
	box(site, "AccentWall", fin, Vector3.new(1.4, 30, 8), look.Accent.Color, look.Accent.Material)
	return {
		{
			X = GARAGE / 2,
			Z = SETBACK / 2,
			Width = main,
			Depth = depth - SETBACK,
			Floors = 1,
			Roof = "Flat",
			IsRoom = true,
			Doors = { 0 },
			HasBigWindows = true,
		},
		{
			X = GARAGE / 2 + 1,
			Z = -2,
			Width = main - 4,
			Depth = depth - 8,
			Floors = 1,
			Bottom = FLOOR_HEIGHT + 1.4,
			Roof = "Flat",
			HasBigWindows = true,
		},
		{
			X = -main / 2,
			Z = 1,
			Width = GARAGE,
			Depth = depth - 8,
			Floors = 1,
			Roof = "Flat",
			HasGarage = true,
			Wall = look.Accent,
		},
	}
end

local function createEstateLook(random: Random): Look
	local look = createLook(random, { WHITE, NEUTRALS[1], BRICKS[2] }, BRICK, ROOFS, SHINGLES)
	look.HasShutters = true
	look.Pitch = 0.42
	return look
end

local function buildEstate(site: Site, look: Look, _: Random): { Volume }
	const WING, SETBACK, PORTICO = 19, 9, 22
	local width, depth = site.Width, site.Depth
	local main = width - WING * 2
	local wallZ = -depth / 2 + SETBACK
	-- Tall columns under a gable, over the front door.
	local columnTop = FLOOR_HEIGHT * 2 - 1
	for index = 0, 3 do
		local x = (index / 3 - 0.5) * (PORTICO - 2)
		local column = Vector3.new(x, columnTop / 2, wallZ - SETBACK + 1.5)
		cylinder(site, "Column", column, columnTop, 1.7, WHITE, STUCCO)
	end
	box(
		site,
		"PorticoBeam",
		Vector3.new(0, columnTop + 0.7, wallZ - SETBACK / 2),
		Vector3.new(PORTICO, 1.4, SETBACK),
		WHITE
	)
	box(
		site,
		"PorchFloor",
		Vector3.new(0, -0.4, wallZ - SETBACK / 2),
		Vector3.new(PORTICO + 1, 1, SETBACK),
		CONCRETE,
		STUCCO
	)
	buildGable(
		site,
		CFrame.new(0, columnTop + 1.4, wallZ - SETBACK / 2 + 3) * CFrame.Angles(0, math.pi / 2, 0),
		SETBACK + 6,
		PORTICO,
		look,
		{ Color = WHITE, Material = STUCCO }
	)
	buildChimney(site, main / 2 - 3, depth / 2 - 6, 38)
	return {
		{
			X = 0,
			Z = SETBACK / 2,
			Width = main,
			Depth = depth - SETBACK,
			Floors = 2,
			Roof = "Hip",
			IsRoom = true,
			Doors = { 0 },
		},
		{
			X = (main + WING) / 2,
			Z = SETBACK / 2 + 1,
			Width = WING,
			Depth = depth - SETBACK - 6,
			Floors = 1,
			Roof = "Gable",
		},
		{
			X = -(main + WING) / 2,
			Z = SETBACK / 2 - 3,
			Width = WING,
			Depth = depth - SETBACK - 6,
			Floors = 1,
			Roof = "GableFront",
			HasGarage = true,
		},
	}
end

const DESIGNS: { [Tier]: { Entry } } = {
	Affordable = {
		{
			Style = "Bungalow",
			Look = sidingLook(PASTELS),
			Design = buildBungalow,
		},
		{
			Style = "Cottage",
			Look = sidingLook(PASTELS),
			Design = buildCottage,
		},
		{
			Style = "Duplex",
			Look = createDuplexLook,
			Design = buildDuplex,
		},
	},
	Middle = {
		{
			Style = "Ranch",
			Look = createRanchLook,
			Design = buildRanch,
		},
		{
			Style = "Colonial",
			Look = createColonialLook,
			Design = buildColonial,
		},
		{
			Style = "Craftsman",
			Look = sidingLook(NEUTRALS),
			Design = buildCraftsman,
		},
		{
			Style = "Gulf Stucco",
			Look = createGulfStuccoLook,
			Design = buildGulfStucco,
		},
	},
	Luxury = {
		{
			Style = "Mediterranean Villa",
			Look = createVillaLook,
			Design = buildVilla,
		},
		{
			Style = "Modern",
			Look = createModernLook,
			Design = buildModern,
		},
		{
			Style = "Estate",
			Look = createEstateLook,
			Design = buildEstate,
		},
	},
}

-- Shrubs along the front wall, clear of the doors and garage.
local function plantFront(site: Site, volumes: { Volume }, random: Random)
	const SHRUBS = { "Shrub", "PinkShrub", "Hedge" }
	for _, volume in volumes do
		if volume.HasGarage or (volume.Bottom or 0) > 0 then
			continue
		end
		for x = -volume.Width / 2 + 2.5, volume.Width / 2 - 2.5, 4.5 do
			local isClear = true
			for _, door in getDoors(volume) do
				isClear = isClear and math.abs(x - door) > DOOR_WIDTH / 2 + 3
			end
			local spot = Vector3.new(volume.X + x, 0.1, volume.Z - volume.Depth / 2 - 2)
			if isClear and random:NextNumber() < 0.7 then
				local shrub = pick(random, SHRUBS)
				local scale = random:NextNumber(0.45, 0.65)
				WorldPlants.plant(shrub, site.Frame * spot, scale, random, site.Model)
			end
		end
	end
end

local function furnish(site: Site, room: Volume)
	local back = room.Z + room.Depth / 2
	-- To one side, so the way in from the door stays open.
	local x = room.X + room.Width / 2 - 7
	local function put(name: string, z: number, turn: number)
		local spot = CFrame.new(x, 0.16, z) * CFrame.Angles(0, turn, 0)
		WorldProps.place(name, site.Frame * spot, site.Model)
	end
	put("Couch_Double", back - 4, 0)
	put("Furniture_CoffeeTable", back - 9, 0)
end

local Module = {}

Module.FloorHeight = FLOOR_HEIGHT

--[[
	Builds one house on a site, picking the design by number so that neighbors can
	differ. Returns its style and where its driveway and front door are.
]]
function Module.build(site: Site, tier: Tier, choice: number, random: Random): House
	local designs = DESIGNS[tier]
	local entry = designs[choice % #designs + 1]
	local look = entry.Look(random)
	box(
		site,
		"Foundation",
		Vector3.new(0, -site.Base / 2, 0),
		Vector3.new(site.Width + 1, site.Base, site.Depth + 1),
		CONCRETE,
		STUCCO
	)
	local volumes = entry.Design(site, look, random)
	local garageX, doorX = nil :: number?, 0
	for _, volume in volumes do
		buildVolume(site, volumes, volume, look, random)
		if volume.HasGarage then
			garageX = volume.X
		end
		if volume.IsRoom then
			local doors = getDoors(volume)
			doorX = volume.X + doors[1]
			if choice % 2 == 0 then
				furnish(site, volume)
			end
		end
	end
	plantFront(site, volumes, random)
	return {
		Style = entry.Style,
		-- Homes without a garage park to the side of the front door.
		GarageX = garageX or (if doorX > 0 then -1 else 1) * (site.Width / 2 - 6),
		DoorX = doorX,
	}
end

--[[
	Builds volumes given by hand, for buildings that share the houses' walls, windows,
	and roofs but aren't one of the designs.
]]
function Module.buildVolumes(site: Site, volumes: { Volume }, look: Look, random: Random)
	box(
		site,
		"Foundation",
		Vector3.new(0, -site.Base / 2, 0),
		Vector3.new(site.Width + 1, site.Base, site.Depth + 1),
		CONCRETE,
		STUCCO
	)
	for _, volume in volumes do
		buildVolume(site, volumes, volume, look, random)
	end
end

--[[
	A hipped clay tile roof over a rectangle, for a building of any kind.
]]
function Module.buildTileRoof(
	site: Site,
	center: Vector3,
	width: number,
	depth: number,
	color: Color3
)
	buildHip(site, CFrame.new(center), width, depth, {
		Wall = { Color = WHITE, Material = STUCCO },
		Accent = { Color = WHITE, Material = STUCCO },
		Roof = { Color = color, Material = TILES },
		Trim = WHITE,
		Door = WHITE,
		HasShutters = false,
		Pitch = 0.5,
	})
end

Module.buildPorch = buildPorch

return Module

--!strict

--[[
	Building pieces shared by the districts. A site's frame sits at the middle of
	its floor, with the street in front (-Z). Sizes and positions are in studs from
	there.
]]

const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")

const PAVING = Color3.fromRGB(190, 184, 172)
const PLANTER = Color3.fromRGB(150, 145, 136)
const DARK_METAL = Color3.fromRGB(52, 56, 60)
const SHOP_GLASS = Color3.fromRGB(150, 178, 186)
const DOOR_GLASS = Color3.fromRGB(70, 92, 104)

export type Site = {
	Frame: CFrame,
	Width: number,
	Depth: number,
	-- From the floor down to below the lowest ground on the lot.
	Base: number,
	-- From the front wall to the sidewalk.
	Gap: number,
	Walk: number,
	-- From the floor down to the top of the sidewalk.
	WalkDrop: number,
	Model: Model,
}
export type Surface = { Color: Color3, Material: Enum.Material }
export type Shaft = {
	X: number?,
	Z: number?,
	Width: number,
	Depth: number,
	Bottom: number,
	Top: number,
	Glass: Color3,
	Trim: Color3,
	TrimMaterial: Enum.Material?,
	BandHeight: number,
	FloorsPerBand: number?,
	FinSpacing: number?,
	FinWidth: number?,
}
export type GroundFloor = {
	Width: number,
	Depth: number,
	Height: number,
	Trim: Color3,
	TrimMaterial: Enum.Material?,
	Shops: { string }?,
	Awning: Color3?,
	-- Leaves a real room behind an open doorway, for an interior to go in later.
	IsHollow: boolean?,
}

const ASPHALT: Surface = {
	Color = Color3.fromRGB(72, 74, 78),
	Material = Enum.Material.Asphalt,
}

local Module = {}

Module.FloorHeight = 13

function Module.box(
	site: Site,
	name: string,
	center: Vector3,
	size: Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	local part = WorldRoads.createBox(name, size, site.Frame * CFrame.new(center), color)
	part.Material = material or Enum.Material.SmoothPlastic
	part.Parent = site.Model
	return part
end
local box = Module.box

function Module.cylinder(
	site: Site,
	name: string,
	center: Vector3,
	height: number,
	diameter: number,
	color: Color3,
	material: Enum.Material?
): Part
	local part = box(site, name, center, Vector3.new(height, diameter, diameter), color, material)
	part.Shape = Enum.PartType.Cylinder
	part.CFrame *= CFrame.Angles(0, 0, math.pi / 2)
	return part
end

local function makeDecoration(part: BasePart)
	part.CanCollide = false
	part.CanTouch = false
	part.CastShadow = false
end

-- A board that reads from the front, or from behind when isBack is set.
function Module.sign(
	site: Site,
	text: string,
	center: Vector3,
	size: Vector2,
	boardColor: Color3,
	textColor: Color3,
	isBack: boolean?
)
	local board = box(site, "Sign", center, Vector3.new(size.X, size.Y, 0.4), boardColor)
	makeDecoration(board)
	local gui = Instance.new("SurfaceGui")
	gui.Face = if isBack then Enum.NormalId.Back else Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = if size.Y > 6 then 10 else 24
	gui.LightInfluence = 0.4
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.92, 0.8)
	label.Position = UDim2.fromScale(0.04, 0.1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.TextColor3 = textColor
	label.TextScaled = true
	label.Parent = gui
	gui.Parent = board
end

-- A stretch of tower: a glass core wrapped in floor bands and upright fins.
function Module.shaft(site: Site, spec: Shaft)
	local x, z = spec.X or 0, spec.Z or 0
	local width, depth = spec.Width, spec.Depth
	local height = spec.Top - spec.Bottom
	local core = box(
		site,
		"Glass",
		Vector3.new(x, spec.Bottom + height / 2, z),
		Vector3.new(width - 3, height, depth - 3),
		spec.Glass,
		Enum.Material.Glass
	)
	core.Reflectance = 0.12

	local bandGap = Module.FloorHeight * (spec.FloorsPerBand or 1)
	local bands = math.max(math.round(height / bandGap), 1)
	for index = 0, bands do
		local y = spec.Bottom + height * index / bands
		-- The first and last bands stay inside the shaft's height.
		y = math.clamp(y, spec.Bottom + spec.BandHeight / 2, spec.Top - spec.BandHeight / 2)
		box(
			site,
			"FloorBand",
			Vector3.new(x, y, z),
			Vector3.new(width - 1, spec.BandHeight, depth - 1),
			spec.Trim,
			spec.TrimMaterial
		)
	end

	local spacing = spec.FinSpacing
	if not spacing then
		return
	end
	local finWidth = spec.FinWidth or 1
	const FIN_DEPTH = 2
	local middle = spec.Bottom + height / 2
	local columns = math.max(math.round(width / spacing), 1)
	for index = 0, columns do
		local reach = width / 2 - finWidth / 2
		local offset = math.clamp(-width / 2 + width * index / columns, -reach, reach)
		for _, side in { -1, 1 } do
			box(
				site,
				"Fin",
				Vector3.new(x + offset, middle, z + side * (depth - FIN_DEPTH) / 2),
				Vector3.new(finWidth, height, FIN_DEPTH),
				spec.Trim,
				spec.TrimMaterial
			)
		end
	end
	local rows = math.max(math.round(depth / spacing), 1)
	for index = 1, rows - 1 do
		local offset = -depth / 2 + depth * index / rows
		for _, side in { -1, 1 } do
			box(
				site,
				"Fin",
				Vector3.new(x + side * (width - FIN_DEPTH) / 2, middle, z + offset),
				Vector3.new(FIN_DEPTH, height, finWidth),
				spec.Trim,
				spec.TrimMaterial
			)
		end
	end
end

function Module.roof(site: Site, center: Vector3, width: number, depth: number, trim: Color3)
	const WALL_HEIGHT = 4
	local wallY = center.Y + WALL_HEIGHT / 2
	for _, side in { -1, 1 } do
		box(
			site,
			"RoofWall",
			Vector3.new(center.X, wallY, center.Z + side * (depth / 2 - 0.6)),
			Vector3.new(width, WALL_HEIGHT, 1.2),
			trim
		)
		box(
			site,
			"RoofWall",
			Vector3.new(center.X + side * (width / 2 - 0.6), wallY, center.Z),
			Vector3.new(1.2, WALL_HEIGHT, depth - 2.4),
			trim
		)
	end
	box(
		site,
		"RoofPlant",
		center + Vector3.new(width * 0.1, 5, depth * 0.12),
		Vector3.new(width * 0.42, 10, depth * 0.36),
		trim:Lerp(DARK_METAL, 0.35),
		Enum.Material.Metal
	)
	for index = 0, 1 do
		box(
			site,
			"RoofUnit",
			center + Vector3.new(-width * 0.3, 2.5, depth * (0.22 - index * 0.3)),
			Vector3.new(8, 5, 8),
			Color3.fromRGB(165, 168, 170),
			Enum.Material.Metal
		)
	end
end

--[[
	Records a building's main room, for WorldInteriors to fit out. The center is on
	the room's floor, and size is the clear space inside the walls.
]]
function Module.recordRoom(site: Site, center: Vector3, size: Vector3, doorX: number)
	-- A building's first room is the one with its front door.
	if site.Model:GetAttribute("RoomFrame") then
		return
	end
	site.Model:SetAttribute("RoomFrame", site.Frame * CFrame.new(center))
	site.Model:SetAttribute("RoomSize", size)
	site.Model:SetAttribute("RoomDoorX", doorX)
end

local function buildRoom(site: Site, spec: GroundFloor)
	local wallHeight = spec.Height - 4
	local wall = Color3.fromRGB(226, 220, 208)
	const FRONT, INSET = 2.2, 2.8
	Module.recordRoom(
		site,
		Vector3.new(0, 0, (FRONT - INSET) / 2),
		Vector3.new(spec.Width - INSET * 2, wallHeight, spec.Depth - FRONT - INSET),
		0
	)
	box(
		site,
		"RoomWall",
		Vector3.new(0, wallHeight / 2, spec.Depth / 2 - 1.8),
		Vector3.new(spec.Width - 1.6, wallHeight, 2),
		wall
	)
	for _, side in { -1, 1 } do
		box(
			site,
			"RoomWall",
			Vector3.new(side * (spec.Width / 2 - 1.8), wallHeight / 2, 0),
			Vector3.new(2, wallHeight, spec.Depth - 4),
			wall
		)
		-- The outside of that wall, set just behind the columns.
		box(
			site,
			"SideWall",
			Vector3.new(side * (spec.Width / 2 - 0.45), wallHeight / 2, 0),
			Vector3.new(0.6, wallHeight, spec.Depth - 3),
			spec.Trim:Lerp(Color3.new(1, 1, 1), 0.12),
			spec.TrimMaterial
		)
	end
	box(
		site,
		"SideWall",
		Vector3.new(0, wallHeight / 2, spec.Depth / 2 - 0.45),
		Vector3.new(spec.Width - 3, wallHeight, 0.6),
		spec.Trim:Lerp(Color3.new(1, 1, 1), 0.12),
		spec.TrimMaterial
	)
	local lamp = box(
		site,
		"RoomLight",
		Vector3.new(0, wallHeight - 0.3, 0),
		Vector3.new(spec.Width * 0.5, 0.4, spec.Depth * 0.4),
		Color3.fromRGB(255, 244, 222),
		Enum.Material.Neon
	)
	makeDecoration(lamp)
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Bottom
	light.Range = 40
	light.Angle = 150
	light.Brightness = 0.8
	light.Parent = lamp
end

local function buildEntrance(site: Site, spec: GroundFloor, bayWidth: number)
	const DOORWAY = 11
	const DOOR_HEIGHT = 10
	local front = -spec.Depth / 2
	local openHeight = spec.Height - 4
	local clearWidth = bayWidth - 2.5
	local transom = box(
		site,
		"Transom",
		Vector3.new(0, (DOOR_HEIGHT + openHeight) / 2, front + 1.6),
		Vector3.new(clearWidth, openHeight - DOOR_HEIGHT, 0.5),
		SHOP_GLASS,
		Enum.Material.Glass
	)
	transom.Reflectance = 0.1
	local jamb = (clearWidth - DOORWAY) / 2
	for _, side in { -1, 1 } do
		if jamb > 0.2 then
			box(
				site,
				"DoorFrame",
				Vector3.new(side * (DOORWAY + jamb) / 2, DOOR_HEIGHT / 2, front + 1.6),
				Vector3.new(jamb, DOOR_HEIGHT, 0.8),
				DARK_METAL,
				Enum.Material.Metal
			)
		end
		if spec.IsHollow then
			continue
		end
		box(
			site,
			"Door",
			Vector3.new(side * DOORWAY / 4, DOOR_HEIGHT / 2, front + 1.5),
			Vector3.new(DOORWAY / 2 - 0.2, DOOR_HEIGHT, 0.5),
			DOOR_GLASS,
			Enum.Material.Glass
		)
		makeDecoration(
			box(
				site,
				"DoorHandle",
				Vector3.new(side * 0.8, 4.4, front + 1.1),
				Vector3.new(0.25, 3, 0.3),
				Color3.fromRGB(210, 190, 140),
				Enum.Material.Metal
			)
		)
	end
	box(
		site,
		"Canopy",
		Vector3.new(0, DOOR_HEIGHT + 1.6, front - 3),
		Vector3.new(bayWidth + 3, 0.9, 9),
		DARK_METAL,
		Enum.Material.Metal
	)
end

--[[
	The street-level floor: columns, a wide header, shop windows with signs, and an
	entrance in the middle bay.
]]
function Module.groundFloor(site: Site, spec: GroundFloor)
	local width, depth, height = spec.Width, spec.Depth, spec.Height
	local front = -depth / 2
	local bays = math.max(math.floor(width / 17), 3)
	if bays % 2 == 0 then
		bays -= 1
	end
	local bayWidth = width / bays
	if spec.IsHollow then
		buildRoom(site, spec)
	else
		box(
			site,
			"GroundCore",
			Vector3.new(0, height / 2, 0.5),
			Vector3.new(width - 4, height, depth - 5),
			Color3.fromRGB(62, 72, 78),
			Enum.Material.Glass
		)
	end
	box(
		site,
		"Header",
		Vector3.new(0, height - 2, 0),
		Vector3.new(width, 4, depth),
		spec.Trim,
		spec.TrimMaterial
	)
	for index = 0, bays do
		local reach = width / 2 - 1.25
		local x = math.clamp(-width / 2 + index * bayWidth, -reach, reach)
		for _, side in { -1, 1 } do
			box(
				site,
				"Column",
				Vector3.new(x, height / 2, side * (depth / 2 - 1.25)),
				Vector3.new(2.5, height, 2.5),
				spec.Trim,
				spec.TrimMaterial
			)
		end
	end
	local sideColumns = math.max(math.round(depth / 20), 2)
	for index = 1, sideColumns - 1 do
		for _, side in { -1, 1 } do
			box(
				site,
				"Column",
				Vector3.new(
					side * (width / 2 - 1.25),
					height / 2,
					front + depth * index / sideColumns
				),
				Vector3.new(2.5, height, 2.5),
				spec.Trim,
				spec.TrimMaterial
			)
		end
	end

	local shops = spec.Shops or {}
	local middle = (bays + 1) / 2
	local shopIndex = 0
	for bay = 1, bays do
		if bay == middle then
			continue
		end
		local x = -width / 2 + (bay - 0.5) * bayWidth
		local pane = box(
			site,
			"ShopWindow",
			Vector3.new(x, (height - 4) / 2 + 0.75, front + 1.6),
			Vector3.new(bayWidth - 2.5, height - 5.5, 0.5),
			SHOP_GLASS,
			Enum.Material.Glass
		)
		pane.Transparency = if spec.IsHollow then 0.55 else 0
		pane.Reflectance = 0.1
		box(
			site,
			"WindowSill",
			Vector3.new(x, 0.75, front + 1.4),
			Vector3.new(bayWidth - 2.5, 1.5, 1),
			DARK_METAL
		)
		shopIndex += 1
		local shop = shops[shopIndex]
		if shop then
			Module.sign(
				site,
				shop,
				Vector3.new(x, height - 2, front - 0.2),
				Vector2.new(bayWidth - 3, 2.8),
				DARK_METAL,
				Color3.fromRGB(250, 244, 228)
			)
		end
		if shop and spec.Awning then
			local awning = box(
				site,
				"Awning",
				Vector3.new(x, height - 5.4, front - 2.2),
				Vector3.new(bayWidth - 3, 0.4, 5.5),
				spec.Awning,
				Enum.Material.Fabric
			)
			awning.CFrame *= CFrame.Angles(math.rad(-20), 0, 0)
			awning.CanCollide = false
		end
	end
	buildEntrance(site, spec, bayWidth)
end

function Module.planter(site: Site, center: Vector3, length: number, random: Random)
	const SPACING = 3.2
	const SHRUBS = { "PinkShrub", "Shrub", "Hedge" }
	box(
		site,
		"Planter",
		center + Vector3.yAxis,
		Vector3.new(length, 2, 4),
		PLANTER,
		Enum.Material.Concrete
	)
	local count = length // SPACING
	for index = 1, count do
		local x = (index - (count + 1) / 2) * SPACING
		local name = SHRUBS[index % #SHRUBS + 1]
		local scale = random:NextNumber(0.6, 0.75) * if name == "Hedge" then 1.3 else 1
		local foot = site.Frame * (center + Vector3.new(x, 1.9, 0))
		WorldPlants.plant(name, foot, scale, random, site.Model)
	end
end

function Module.bench(site: Site, center: Vector3)
	WorldProps.place("Bench", site.Frame * CFrame.new(center), site.Model)
end

function Module.patioTable(site: Site, center: Vector3, color: Color3)
	const TABLE_TOP = Color3.fromRGB(238, 238, 234)
	local up = Vector3.yAxis
	Module.cylinder(site, "TableTop", center + up * 3, 0.4, 4.5, TABLE_TOP)
	Module.cylinder(site, "TablePole", center + up * 4.5, 9, 0.4, DARK_METAL)
	local shade = Module.cylinder(site, "Umbrella", center + up * 9, 0.6, 9, color)
	shade.CanCollide = false
	for _, side in { -1, 1 } do
		local turn = CFrame.Angles(0, side * math.pi / 2, 0)
		local seat = site.Frame * CFrame.new(center + Vector3.new(side * 3.6, 0, 0)) * turn
		WorldProps.place("CafeChair", seat, site.Model)
	end
end

function Module.diningTable(site: Site, center: Vector3)
	const WOOD = Color3.fromRGB(150, 108, 70)
	Module.cylinder(
		site,
		"TableTop",
		center + Vector3.yAxis * 3,
		0.4,
		4.4,
		WOOD,
		Enum.Material.Wood
	)
	Module.cylinder(site, "TablePole", center + Vector3.yAxis * 1.5, 3, 0.5, DARK_METAL)
	for _, side in { -1, 1 } do
		local seat = CFrame.new(center + Vector3.new(side * 3.4, 0, 0))
			* CFrame.Angles(0, side * math.pi / 2, 0)
		WorldProps.place("CafeChair", site.Frame * seat, site.Model)
	end
end

local function layPaving(site: Site, from: Vector3, to: Vector3, width: number, surface: Surface)
	const THICKNESS = 4
	local length = (to - from).Magnitude
	if length < 0.1 then
		return
	end
	local slab = box(
		site,
		"Driveway",
		Vector3.zero,
		Vector3.new(width, THICKNESS, length + 0.1),
		surface.Color,
		surface.Material
	)
	slab.CFrame = site.Frame
		* CFrame.lookAt(from:Lerp(to, 0.5), to)
		* CFrame.new(0, -THICKNESS / 2, 0)
end

--[[
	A driveway from the front wall, across the sidewalk, and down to the street.
]]
function Module.driveway(site: Site, x: number, width: number, surface: Surface?)
	local finish = surface or ASPHALT
	if site.Gap == 0 then
		return
	end
	const LIFT = 0.06 -- keeps it from flickering against the sidewalk
	const CURB, CURB_RAMP = 0.6, 4
	local walkY = -site.WalkDrop + LIFT
	local front = -site.Depth / 2
	local walkStart = front - site.Gap
	local curb = walkStart - site.Walk
	layPaving(site, Vector3.new(x, LIFT, front), Vector3.new(x, walkY, walkStart), width, finish)
	layPaving(site, Vector3.new(x, walkY, walkStart), Vector3.new(x, walkY, curb), width, finish)
	local street = Vector3.new(x, walkY - CURB, curb - CURB_RAMP)
	layPaving(site, Vector3.new(x, walkY, curb), street, width, finish)
end

--[[
	A walk from the front wall to the near edge of the sidewalk.
]]
function Module.frontWalk(site: Site, x: number, width: number, surface: Surface)
	const LIFT = 0.04
	local front = -site.Depth / 2
	local foot = Vector3.new(x, LIFT - site.WalkDrop, front - site.Gap)
	layPaving(site, Vector3.new(x, LIFT, front), foot, width, surface)
end

--[[
	Levels the lot: a foundation under the building and paving from its front wall
	to the sidewalk, planted when there is room and a random is given.
]]
function Module.grounds(site: Site, random: Random?)
	const WIDE_GAP = 45
	local width, depth, gap = site.Width, site.Depth, site.Gap
	local pathWidth = math.max(width * 0.4, 26)
	box(
		site,
		"Foundation",
		Vector3.new(0, -site.Base / 2, 0),
		Vector3.new(width + 3, site.Base, depth + 3),
		PAVING,
		Enum.Material.Concrete
	)
	if gap <= 2 then
		return
	end
	local isPath = gap > WIDE_GAP
	-- A hair lower than the floor and sidewalk it runs under, so none flicker.
	box(
		site,
		"Forecourt",
		Vector3.new(0, -site.Base / 2 - 0.05, -(depth + gap) / 2),
		Vector3.new(if isPath then pathWidth else width, site.Base, gap),
		PAVING,
		Enum.Material.Pavement
	)
	if gap < 9 or not random then
		return
	end
	local x = if isPath then pathWidth / 2 - 7 else width / 2 - 9
	for _, side in { -1, 1 } do
		Module.planter(site, Vector3.new(side * x, 0, -depth / 2 - gap + 4), 12, random)
		if gap > 16 then
			local foot = site.Frame * Vector3.new(side * x, 0, -depth / 2 - gap + 10)
			WorldPlants.palm(foot, random, site.Model)
			Module.bench(site, Vector3.new(side * (x - 9), 0, -depth / 2 - gap + 4))
		end
	end
end

return Module

--!strict

--[[
	The prison's buildings and the rooms in them. Everything is placed in world X and
	Z, with Y measured from the compound's ground floor. North is -Z.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldProps = require("./WorldProps")

type Site = WorldArchitecture.Site
type Fill = "Door" | "Window" | "Gap"
-- A hole in a wall. At is its middle, in world X or Z along the wall.
export type Opening = {
	At: number,
	Width: number,
	Bottom: number,
	Top: number,
	Fill: Fill,
	-- The way its door slides, along the wall.
	Slide: number?,
}
type Side = { Openings: { Opening }?, Windows: boolean? }
export type Shell = {
	X1: number,
	X2: number,
	Z1: number,
	Z2: number,
	Height: number,
	North: Side?,
	South: Side?,
	East: Side?,
	West: Side?,
	WindowBottom: number?,
	WindowTop: number?,
}

const CONCRETE = Color3.fromRGB(186, 181, 170)
const PALE = Color3.fromRGB(214, 210, 200)
const DARK = Color3.fromRGB(88, 92, 98)
const STEEL = Color3.fromRGB(120, 126, 132)
const NAVY = Color3.fromRGB(28, 44, 74)
const CREAM = Color3.fromRGB(250, 244, 228)
const FLOOR = Color3.fromRGB(150, 152, 150)
const TILE = Color3.fromRGB(148, 158, 160)
const GLASS = Color3.fromRGB(150, 178, 186)
const YELLOW = Color3.fromRGB(222, 178, 60)

const WALL = 1.5
const PARTITION = 0.8
const DOOR_WIDTH, DOOR_HEIGHT = 6, 8.5

local box = WorldArchitecture.box

local Module = {}

function Module.createSite(name: string, level: number): Site
	local model = Instance.new("Model")
	model.Name = name
	return {
		Frame = CFrame.new(0, level, 0),
		Width = 0,
		Depth = 0,
		Base = 4,
		Gap = 0,
		Walk = 0,
		WalkDrop = 0,
		Model = model,
	}
end

-- Turned by degrees, a prop's front faces north at 0, west at 90, south at 180,
-- and east at -90.
local function put(site: Site, name: string, x: number, z: number, degrees: number, y: number?)
	local spot = CFrame.new(x, y or 0.1, z) * CFrame.Angles(0, math.rad(degrees), 0)
	return WorldProps.place(name, site.Frame * spot, site.Model)
end
Module.put = put

-- A board whose face looks along facing.
function Module.label(site: Site, text: string, position: Vector3, size: Vector2, facing: Vector3)
	local view = table.clone(site)
	view.Frame = site.Frame * CFrame.lookAlong(position, facing)
	WorldArchitecture.sign(view, text, Vector3.zero, size, NAVY, CREAM)
end
local label = Module.label

-- An unseen box that later gameplay can use to tell which room a player is in.
local function markRoom(site: Site, room: string, x1: number, x2: number, z1: number, z2: number)
	const HEIGHT = 10
	local zone = box(
		site,
		"RoomZone",
		Vector3.new((x1 + x2) / 2, HEIGHT / 2, (z1 + z2) / 2),
		Vector3.new(x2 - x1, HEIGHT, z2 - z1),
		NAVY
	)
	zone.Transparency = 1
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.CastShadow = false
	zone:SetAttribute("Room", room)
	zone:SetAttribute("ReservedFor", "PrisonGameplay")
	return zone
end

local function door(at: number, slide: number?): Opening
	return {
		At = at,
		Width = DOOR_WIDTH,
		Bottom = 0,
		Top = DOOR_HEIGHT,
		Fill = "Door",
		Slide = slide or 1,
	}
end

local function gap(at: number, width: number, top: number?): Opening
	return { At = at, Width = width, Bottom = 0, Top = top or 10, Fill = "Gap" }
end
Module.gap = gap

local function window(at: number, width: number, bottom: number, top: number): Opening
	return { At = at, Width = width, Bottom = bottom, Top = top, Fill = "Window" }
end
Module.window = window

--[[
	A straight wall along X or Z with holes in it. Doors stand open, slid along the
	side that inside points to: 1 for the right of from looking toward to, -1 for
	the left. Without it the wall has no painted stripe.
]]
function Module.wall(
	site: Site,
	from: Vector3,
	to: Vector3,
	height: number,
	thickness: number,
	color: Color3,
	openings: { Opening }?,
	inside: number?
)
	local isAlongX = math.abs(to.X - from.X) > math.abs(to.Z - from.Z)
	local start = if isAlongX then from.X else from.Z
	local length = (to - from).Magnitude
	local frame = CFrame.lookAt(from, to)
	local function piece(
		name: string,
		near: number,
		far: number,
		bottom: number,
		top: number,
		wide: number,
		tint: Color3,
		material: Enum.Material
	): Part?
		if far - near < 0.05 or top - bottom < 0.05 then
			return nil
		end
		local part = box(
			site,
			name,
			Vector3.zero,
			Vector3.new(wide, top - bottom, far - near),
			tint,
			material
		)
		part.CFrame = site.Frame * frame * CFrame.new(0, (bottom + top) / 2, -(near + far) / 2)
		if inside and name == "Wall" and bottom < 3 and top > 4 then
			local stripe = box(
				site,
				"WallStripe",
				Vector3.zero,
				Vector3.new(wide + 0.08, 0.6, far - near),
				NAVY
			)
			stripe.CFrame = site.Frame * frame * CFrame.new(0, 3.4, -(near + far) / 2)
			stripe.CanCollide = false
			stripe.CastShadow = false
		end
		return part
	end

	local sorted: { Opening } = table.clone(openings or {})
	table.sort(sorted, function(a, b)
		return a.At < b.At
	end)
	local cursor = 0
	local concrete = if thickness < 1 then Enum.Material.Plaster else Enum.Material.Concrete
	for _, opening in sorted do
		local middle = opening.At - start
		local near, far = middle - opening.Width / 2, middle + opening.Width / 2
		piece("Wall", cursor, near, 0, height, thickness, color, concrete)
		piece("Wall", near, far, 0, opening.Bottom, thickness, color, concrete)
		piece("Wall", near, far, opening.Top, height, thickness, color, concrete)
		cursor = far
		if opening.Fill == "Window" then
			local pane = piece(
				"Window",
				near,
				far,
				opening.Bottom,
				opening.Top,
				0.3,
				GLASS,
				Enum.Material.Glass
			)
			if pane then
				pane.Transparency = 0.5
				pane.Reflectance = 0.1
			end
		elseif opening.Fill == "Door" then
			local side = inside or 1
			local shift = (opening.Slide or 1) * (opening.Width / 2 + 3.2)
			local leaf = frame
				* CFrame.new(side * (thickness / 2 + 0.4), 0.1, -(middle + shift))
				* CFrame.Angles(0, math.pi / 2, 0)
			WorldProps.place("SteelDoorBarred", site.Frame * leaf, site.Model)
		end
	end
	piece("Wall", cursor, length, 0, height, thickness, color, concrete)
end
local wall = Module.wall

local function addWindows(openings: { Opening }, from: number, to: number, shell: Shell)
	const SPACING, WIDTH = 11, 5
	local bottom, top = shell.WindowBottom or 4, shell.WindowTop or 9.5
	local count = math.max(math.floor((to - from) / SPACING), 1)
	for index = 1, count do
		local at = from + (index - 0.5) * (to - from) / count
		local isFree = true
		for _, opening in openings do
			-- Leaves room for a door and the leaf slid beside it.
			local reach = if opening.Fill == "Window" then 0 else 10
			local middle = opening.At + (opening.Slide or 0) * 3
			if math.abs(middle - at) < reach + WIDTH / 2 then
				isFree = false
			end
		end
		if isFree then
			table.insert(openings, window(at, WIDTH, bottom, top))
		end
	end
end

--[[
	A flat-roofed building: floor, roof, parapet, and a wall on each side given.
]]
function Module.shell(site: Site, shell: Shell)
	local x1, x2, z1, z2, height = shell.X1, shell.X2, shell.Z1, shell.Z2, shell.Height
	local middle = Vector3.new((x1 + x2) / 2, 0, (z1 + z2) / 2)
	local width, depth = x2 - x1, z2 - z1
	local concrete = Enum.Material.Concrete
	box(
		site,
		"Floor",
		middle - Vector3.yAxis * 0.9,
		Vector3.new(width - 0.1, 2, depth - 0.1),
		FLOOR,
		concrete
	)
	box(
		site,
		"Roof",
		middle + Vector3.yAxis * (height + 0.75),
		Vector3.new(width, 1.5, depth),
		PALE,
		concrete
	)
	box(
		site,
		"Roofing",
		middle + Vector3.yAxis * (height + 1.52),
		Vector3.new(width - 2, 0.1, depth - 2),
		DARK,
		Enum.Material.Slate
	)
	for _, side in { -1, 1 } do
		box(
			site,
			"Fascia",
			middle + Vector3.new(0, height + 0.75, side * (depth / 2 + 0.3)),
			Vector3.new(width + 1.2, 1.5, 0.6),
			NAVY
		)
		box(
			site,
			"Fascia",
			middle + Vector3.new(side * (width / 2 + 0.3), height + 0.75, 0),
			Vector3.new(0.6, 1.5, depth),
			NAVY
		)
		box(
			site,
			"Parapet",
			middle + Vector3.new(0, height + 2.75, side * (depth / 2 - 0.5)),
			Vector3.new(width, 2.5, 1),
			PALE,
			concrete
		)
		box(
			site,
			"Parapet",
			middle + Vector3.new(side * (width / 2 - 0.5), height + 2.75, 0),
			Vector3.new(1, 2.5, depth - 2),
			PALE,
			concrete
		)
	end

	local inset = WALL / 2
	local function build(side: Side?, from: Vector3, to: Vector3, inside: number)
		if not side then
			return
		end
		local openings = table.clone(side.Openings or {})
		local isAlongX = from.Z == to.Z
		if side.Windows then
			addWindows(
				openings,
				if isAlongX then from.X else from.Z,
				if isAlongX then to.X else to.Z,
				shell
			)
		end
		wall(site, from, to, height, WALL, CONCRETE, openings, inside)
	end
	build(shell.North, Vector3.new(x1, 0, z1 + inset), Vector3.new(x2, 0, z1 + inset), 1)
	build(shell.South, Vector3.new(x1, 0, z2 - inset), Vector3.new(x2, 0, z2 - inset), -1)
	local near, far = z1 + WALL, z2 - WALL
	build(shell.West, Vector3.new(x1 + inset, 0, near), Vector3.new(x1 + inset, 0, far), -1)
	build(shell.East, Vector3.new(x2 - inset, 0, near), Vector3.new(x2 - inset, 0, far), 1)
end
local shell = Module.shell

-- A wall between rooms, from one point to another on the floor.
local function divide(
	site: Site,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	height: number,
	openings: { Opening }?
)
	local from, to = Vector3.new(x1, 0, z1), Vector3.new(x2, 0, z2)
	wall(site, from, to, height, PARTITION, PALE, openings, 1)
end

-- Hangs a lamp from a ceiling at this height.
local function hangLamp(site: Site, x: number, z: number, height: number)
	const DROP = 6
	put(site, "CeilingLight", x, z, 0, height - DROP)
end
Module.hangLamp = hangLamp

-- A flat lamp for ceilings too low to hang one from.
local function panelLamp(site: Site, x: number, z: number, height: number)
	local lamp = box(
		site,
		"PanelLamp",
		Vector3.new(x, height - 0.15, z),
		Vector3.new(6, 0.3, 1.2),
		Color3.fromRGB(255, 246, 228),
		Enum.Material.Neon
	)
	lamp.CanCollide = false
	lamp.CastShadow = false
	local glow = Instance.new("SurfaceLight")
	glow.Face = Enum.NormalId.Bottom
	glow.Angle = 150
	glow.Range = 22
	glow.Brightness = 0.7
	glow.Parent = lamp
end
Module.panelLamp = panelLamp

local function light(site: Site, x1: number, x2: number, z1: number, z2: number, height: number)
	const SPACING = 30
	local columns = math.max(math.round((x2 - x1) / SPACING), 1)
	local rows = math.max(math.round((z2 - z1) / SPACING), 1)
	for column = 1, columns do
		for row = 1, rows do
			local x = x1 + (column - 0.5) * (x2 - x1) / columns
			local z = z1 + (row - 0.5) * (z2 - z1) / rows
			hangLamp(site, x, z, height)
		end
	end
end

local function coverFloor(site: Site, x1: number, x2: number, z1: number, z2: number, color: Color3)
	box(
		site,
		"RoomFloor",
		Vector3.new((x1 + x2) / 2, 0.06, (z1 + z2) / 2),
		Vector3.new(x2 - x1, 0.16, z2 - z1),
		color
	)
end

local function dressRoof(site: Site, spec: Shell)
	local top = spec.Height + 1.5
	local function at(x: number, z: number): (number, number)
		return spec.X1 + (spec.X2 - spec.X1) * x, spec.Z1 + (spec.Z2 - spec.Z1) * z
	end
	local unitX, unitZ = at(0.25, 0.5)
	put(site, "RoofAC", unitX, unitZ, 0, top)
	local ventX, ventZ = at(0.75, 0.5)
	put(site, "RoofVent", ventX, ventZ, 0, top)
end

local function desk(site: Site, x: number, z: number, degrees: number)
	local turn = math.rad(degrees)
	put(site, "Furniture_Study_Desk", x, z, degrees)
	put(site, "Study_OfficeChair", x + math.sin(turn) * 3.6, z + math.cos(turn) * 3.6, degrees)
end

-- A railing with two bars. Its ends are on the floor it guards.
local function rail(site: Site, from: Vector3, to: Vector3)
	const HEIGHT, POST_GAP = 3.4, 8
	local length = (to - from).Magnitude
	for _, y in { HEIGHT, HEIGHT / 2 } do
		local bar = box(
			site,
			"Rail",
			Vector3.zero,
			Vector3.new(0.25, 0.25, length),
			STEEL,
			Enum.Material.Metal
		)
		bar.CFrame = site.Frame * CFrame.lookAt(from:Lerp(to, 0.5), to) * CFrame.new(0, y, 0)
	end
	local count = math.max(math.ceil(length / POST_GAP), 1)
	for index = 0, count do
		local foot = from:Lerp(to, index / count)
		box(
			site,
			"RailPost",
			foot + Vector3.yAxis * HEIGHT / 2,
			Vector3.new(0.3, HEIGHT, 0.3),
			STEEL,
			Enum.Material.Metal
		)
	end
end
Module.rail = rail

-- The front building: visitors come in from the south, and inmates from the north.
local function buildAdministration(level: number): Site
	local site = Module.createSite("PrisonAdministration", level)
	local spec: Shell = {
		X1 = 2800,
		X2 = 3000,
		Z1 = -3410,
		Z2 = -3350,
		Height = 17,
		South = { Openings = { gap(2900, 16, 11) }, Windows = true },
		North = { Openings = { door(2900), door(2826) }, Windows = true },
		West = { Windows = true },
		East = { Openings = { door(-3398, 1) }, Windows = true },
		WindowTop = 11,
	}
	shell(site, spec)
	dressRoof(site, spec)
	local height = spec.Height

	-- A taller entrance hall front, with the facility's name over the doors.
	for _, side in { -1, 1 } do
		box(
			site,
			"EntrancePier",
			Vector3.new(2900 + side * 24, 13, -3347.3),
			Vector3.new(8, 26, 8),
			PALE,
			Enum.Material.Concrete
		)
	end
	box(
		site,
		"EntranceBeam",
		Vector3.new(2900, 19, -3347.5),
		Vector3.new(40, 14, 5),
		CONCRETE,
		Enum.Material.Concrete
	)
	box(
		site,
		"Canopy",
		Vector3.new(2900, 11.6, -3340),
		Vector3.new(40, 0.8, 18),
		DARK,
		Enum.Material.Metal
	)
	label(
		site,
		"SOLMARE BAY CORRECTIONAL FACILITY",
		Vector3.new(2900, 20, -3344.8),
		Vector2.new(38, 5),
		Vector3.zAxis
	)
	label(
		site,
		"Administration and Visitor Center",
		Vector3.new(2900, 15.4, -3344.8),
		Vector2.new(34, 2.4),
		Vector3.zAxis
	)

	-- Lobby and security checkpoint, between the two wings.
	divide(site, 2870, -3408.5, 2870, -3351.5, height, { door(-3396) })
	divide(site, 2930, -3408.5, 2930, -3351.5, height, { door(-3364), door(-3396) })
	divide(site, 2870, -3382, 2930, -3382, height, { gap(2900, 18) })
	coverFloor(site, 2871, 2929, -3381, -3351.5, TILE)
	markRoom(site, "VisitorLobby", 2871, 2929, -3381.5, -3352)
	markRoom(site, "SecurityCheckpoint", 2871, 2929, -3408, -3382.5)
	for _, x in { 2896, 2904 } do
		put(site, "MetalDetector", x, -3385, 180)
	end
	put(site, "AdminConsole", 2918, -3390, 90)
	put(site, "Study_OfficeChair", 2922, -3390, 90)
	for index = 0, 3 do
		put(site, "ShopCounter", 2880 + index * 4.8, -3375, 180)
	end
	put(site, "Study_OfficeChair", 2883, -3378.6, 180)
	put(site, "Study_OfficeChair", 2892, -3378.6, 180)
	label(
		site,
		"Visitor Check-In",
		Vector3.new(2885, 12, -3381.3),
		Vector2.new(18, 2),
		Vector3.zAxis
	)
	for _, z in { -3373, -3364.5 } do
		put(site, "WoodBench", 2873, z, -90)
	end
	put(site, "PlanterSquare", 2876, -3356, 0)
	put(site, "PlanterSquare", 2924, -3356, 0)
	for index = 0, 2 do
		put(site, "Locker", 2912 + index * 2.3, -3380.2, 180)
	end
	light(site, 2871, 2929, -3381, -3352, height)
	light(site, 2871, 2929, -3408, -3383, height)

	-- Visiting room: tables in the middle and glass booths along the far wall.
	markRoom(site, "VisitingRoom", 2802, 2869, -3408, -3352)
	label(
		site,
		"Visiting Room",
		Vector3.new(2870.6, 11, -3396),
		Vector2.new(11, 1.6),
		Vector3.xAxis
	)
	for _, x in { 2824, 2840, 2856 } do
		for _, z in { -3390, -3376 } do
			put(site, "CafeteriaTable", x, z, 0)
		end
	end
	local boothWall = { window(2812, 11, 3, 8), window(2824, 11, 3, 8), window(2836, 11, 3, 8) }
	table.insert(boothWall, gap(2848, 8))
	divide(site, 2801.5, -3363, 2860, -3363, 10, boothWall)
	divide(site, 2860, -3363, 2860, -3351.5, 10)
	for index = 0, 2 do
		local x = 2812 + index * 12
		box(
			site,
			"BoothCounter",
			Vector3.new(x, 3, -3363),
			Vector3.new(11, 0.4, 4),
			STEEL,
			Enum.Material.Metal
		)
		put(site, "Kitchen_DiningChair", x, -3366.5, 180)
		put(site, "Kitchen_DiningChair", x, -3359.5, 0)
		if index > 0 then
			divide(site, x - 6, -3366, x - 6, -3360, 8)
		end
	end
	light(site, 2802, 2869, -3408, -3364, height)
	light(site, 2802, 2860, -3362, -3352, height)

	-- Staff side: offices, the warden, lockers, and the armory.
	divide(site, 2930.4, -3380, 2998.5, -3380, height, { door(2944) })
	divide(site, 2966, -3379.6, 2966, -3351.5, height, { door(-3366) })
	divide(site, 2970, -3408.5, 2970, -3380.4, height, { door(-3390, -1) })
	markRoom(site, "StaffOffice", 2931, 2965, -3379, -3352)
	markRoom(site, "WardenOffice", 2967, 2998, -3379, -3352)
	markRoom(site, "StaffLockerRoom", 2931, 2969, -3408, -3381)
	markRoom(site, "Armory", 2971, 2998, -3408, -3381)
	label(site, "Staff Only", Vector3.new(2929.4, 11, -3364), Vector2.new(9, 1.6), -Vector3.xAxis)
	label(site, "Staff Only", Vector3.new(2929.4, 11, -3396), Vector2.new(9, 1.6), -Vector3.xAxis)
	for _, x in { 2942, 2956 } do
		desk(site, x, -3358, 0)
	end
	put(site, "CorkBoard", 2952, -3379.3, 180, 5)
	put(site, "Metal Shelf", 2962, -3377.5, 180)
	desk(site, 2984, -3374, 180)
	put(site, "Couch_Double", 2984, -3355, 0)
	put(site, "Furniture_Bookshelf_A", 2995, -3377.5, 180)
	put(site, "Rug 2", 2984, -3364, 0)
	for index = 0, 9 do
		put(site, "Locker", 2938 + index * 2.3, -3407, 180)
	end
	put(site, "WoodBench", 2950, -3398, 0)
	put(site, "Couch_Double", 2956, -3384, 0)
	put(site, "CoffeeMachine", 2966, -3382.6, 0, 3.1)
	put(site, "ShopCounter", 2966, -3382.6, 0)
	for _, x in { 2975, 2982 } do
		put(site, "Metal Shelf", x, -3406.5, 180)
	end
	for _, z in { -3390, -3384 } do
		put(site, "CargoCrateLong", 2995.5, z, 90)
	end
	put(site, "PackingDesk", 2982, -3383, 0)
	for _, room in { { 2931, 2965 }, { 2967, 2998 } } do
		light(site, room[1], room[2], -3379, -3352, height)
	end
	light(site, 2931, 2969, -3408, -3381, height)
	light(site, 2971, 2998, -3408, -3381, height)
	return site
end

-- The middle of the prison: every wing opens off it, around a glass control room.
local function buildControl(level: number): Site
	local site = Module.createSite("CentralControl", level)
	local spec: Shell = {
		X1 = 2876,
		X2 = 2924,
		Z1 = -3565,
		Z2 = -3495,
		Height = 24,
		North = { Openings = { gap(2900, 20) } },
		South = { Openings = { door(2900), window(2885, 8, 4, 16), window(2915, 8, 4, 16) } },
	}
	shell(site, spec)
	markRoom(site, "CentralControl", 2890, 2910, -3540, -3520)
	local pane = { window(2900, 18, 3.5, 9.5) }
	divide(site, 2890, -3520, 2910, -3520, 11, pane)
	divide(site, 2890, -3540, 2910, -3540, 11, { door(2905, -1) })
	for _, x in { 2890, 2910 } do
		divide(site, x, -3539.6, x, -3520.4, 11, { window(-3530, 17, 3.5, 9.5) })
	end
	box(
		site,
		"ControlRoof",
		Vector3.new(2900, 11.5, -3530),
		Vector3.new(23, 1, 23),
		NAVY,
		Enum.Material.Metal
	)
	label(site, "Control", Vector3.new(2900, 11.5, -3518.2), Vector2.new(12, 1.6), Vector3.zAxis)
	put(site, "AdminConsole", 2900, -3523.4, 0)
	put(site, "AdminConsole", 2893.4, -3530, 90)
	put(site, "AdminConsole", 2906.6, -3530, -90)
	put(site, "Study_OfficeChair", 2900, -3527.5, 180)
	panelLamp(site, 2900, -3530, 11)
	for _, corner in { { 2883, -3505 }, { 2917, -3505 }, { 2883, -3555 }, { 2917, -3555 } } do
		hangLamp(site, corner[1], corner[2], 24)
	end
	-- Painted lines show inmates which way each wing lies.
	for _, side in { -1, 1 } do
		box(
			site,
			"FloorLine",
			Vector3.new(2900 + side * 17, 0.12, -3530),
			Vector3.new(14, 0.06, 0.6),
			YELLOW
		)
	end
	label(site, "Cell Block A", Vector3.new(2877.8, 12, -3530), Vector2.new(13, 2), Vector3.xAxis)
	label(site, "Cell Block B", Vector3.new(2922.2, 12, -3530), Vector2.new(13, 2), -Vector3.xAxis)
	label(site, "Cafeteria", Vector3.new(2900, 12.4, -3563.2), Vector2.new(13, 2), Vector3.zAxis)
	put(site, "RoofAccess", 2910, -3545, 0, 25.5)
	put(site, "SatDish", 2886, -3510, 0, 25.5)
	return site
end

const CELL_DEPTH, CELL_WIDTH, CELLS = 12, 10, 14
const TIER, WALKWAY = 11.5, 7

-- One row of cells along a side of the block. inward points to the middle.
local function buildCellRow(
	site: Site,
	letter: string,
	x1: number,
	back: number,
	inward: number,
	tier: number
)
	local y = (tier - 1) * TIER
	local front = back + inward * CELL_DEPTH
	local middle = (back + front) / 2
	local first = x1 + 5
	local length = CELLS * CELL_WIDTH
	local facing = if inward > 0 then 180 else 0
	for index = 0, CELLS do
		box(
			site,
			"CellWall",
			Vector3.new(first + index * CELL_WIDTH, y + (TIER - 1) / 2, middle),
			Vector3.new(0.6, TIER - 1, CELL_DEPTH),
			PALE,
			Enum.Material.Concrete
		)
	end
	box(
		site,
		"CellHeader",
		Vector3.new(first + length / 2, y + 9.45, front - inward * 0.3),
		Vector3.new(length, 2.1, 0.6),
		NAVY
	)
	if tier == 1 then
		-- The ends of the row, between the last cell and the outer wall.
		for _, x in { x1 + 3.1, x1 + 146.9 } do
			box(
				site,
				"CellWall",
				Vector3.new(x, (TIER - 1) / 2, front - inward * 0.3),
				Vector3.new(3.2, TIER - 1, 0.6),
				PALE,
				Enum.Material.Concrete
			)
		end
	end
	for index = 1, CELLS do
		local x = first + (index - 0.5) * CELL_WIDTH
		-- A fixed panel of bars, with the gate slid open in front of it.
		put(site, "CellBars", x - 2, front - inward * 0.3, 0, y + 0.02)
		put(site, "CellBars", x - 1.9, front + inward * 0.25, 0, y + 0.02)
		put(site, "PrisonBunk", x - 2.5, back + inward * 3.5, 90, y + 0.02)
		put(site, "SteelToilet", x + 3.2, back + inward * 1.8, facing, y + 0.02)
		local number = (if inward > 0 then 0 else CELLS) + index
		local id = string.format("%s-%d%02d", letter, tier, number)
		local zone =
			markRoom(site, "Cell", x - 4.6, x + 4.6, math.min(back, front), math.max(back, front))
		zone.CFrame += Vector3.yAxis * y
		zone:SetAttribute("CellId", id)
		label(
			site,
			id,
			Vector3.new(x + 2.6, y + 9.4, front + inward * 0.2),
			Vector2.new(4, 1.2),
			Vector3.zAxis * inward
		)
	end
end

--[[
	Two tiers of cells along both sides of a tall day room, with a door at each end.
]]
local function buildCellBlock(level: number, letter: string, x1: number): Site
	const HEIGHT = 30
	local site = Module.createSite(`CellBlock{letter}`, level)
	local x2, z1, z2 = x1 + 150, -3565, -3495
	local slits: { Opening } = {}
	for index = 1, CELLS do
		local x = x1 + 5 + (index - 0.5) * CELL_WIDTH
		table.insert(slits, window(x, 6, 24.5, 28.5))
	end
	-- The end that meets the control hall has no windows.
	local isWest = x1 < 2900
	local inner: Side = { Openings = { door(-3530) } }
	local outer: Side = {
		Openings = { door(-3530), window(-3513, 8, 13, 27), window(-3547, 8, 13, 27) },
	}
	local spec: Shell = {
		X1 = x1,
		X2 = x2,
		Z1 = z1,
		Z2 = z2,
		Height = HEIGHT,
		North = { Openings = slits },
		South = { Openings = slits },
		West = if isWest then outer else inner,
		East = if isWest then inner else outer,
	}
	shell(site, spec)
	markRoom(site, `DayRoom{letter}`, x1 + 2, x2 - 2, -3550, -3510)

	for _, side in { { Back = z1 + WALL, Inward = 1 }, { Back = z2 - WALL, Inward = -1 } } do
		local back, inward = side.Back, side.Inward
		buildCellRow(site, letter, x1, back, inward, 1)
		buildCellRow(site, letter, x1, back, inward, 2)
		-- A narrow barred window for each cell, seen from outside.
		for index = 1, CELLS do
			local x = x1 + 5 + (index - 0.5) * CELL_WIDTH
			for tier = 0, 1 do
				box(
					site,
					"CellWindow",
					Vector3.new(x + 1, tier * TIER + 7.4, back - inward * WALL / 2),
					Vector3.new(1.4, 4, WALL + 0.3),
					DARK,
					Enum.Material.Glass
				)
			end
		end
		local edge = back + inward * (CELL_DEPTH + WALKWAY)
		box(
			site,
			"TierFloor",
			Vector3.new(x1 + 75, TIER - 0.5, (back + edge) / 2),
			Vector3.new(150 - WALL * 2, 1, CELL_DEPTH + WALKWAY),
			FLOOR,
			Enum.Material.Concrete
		)
		box(
			site,
			"CellRoof",
			Vector3.new(x1 + 75, TIER * 2 - 0.5, back + inward * CELL_DEPTH / 2),
			Vector3.new(150 - WALL * 2, 1, CELL_DEPTH),
			PALE,
			Enum.Material.Concrete
		)

		-- Stairs run along the walkway's edge and step off onto it at the top.
		const STEPS, TREAD, STAIR_WIDTH = 12, 1.5, 5
		local foot = x1 + 16
		local stairZ = edge + inward * STAIR_WIDTH / 2
		for step = 1, STEPS do
			local rise = TIER * step / STEPS
			box(
				site,
				"Stair",
				Vector3.new(foot + (step - 0.5) * TREAD, rise - 0.5, stairZ),
				Vector3.new(TREAD + 0.1, 1, STAIR_WIDTH),
				STEEL,
				Enum.Material.DiamondPlate
			)
		end
		local top = foot + STEPS * TREAD
		box(
			site,
			"StairLanding",
			Vector3.new(top + 2.5, TIER - 0.5, stairZ),
			Vector3.new(5, 1, STAIR_WIDTH),
			STEEL,
			Enum.Material.DiamondPlate
		)
		local stairSide = edge + inward * (STAIR_WIDTH - 0.15)
		rail(site, Vector3.new(foot, 0.5, stairSide), Vector3.new(top, TIER, stairSide))
		rail(site, Vector3.new(top, TIER, stairSide), Vector3.new(top + 5, TIER, stairSide))
		rail(site, Vector3.new(top + 5, TIER, stairSide), Vector3.new(top + 5, TIER, edge))
		-- The walkway's own railing, open at the landing and at the bridge.
		local guard = edge - inward * 0.15
		local function guardTier(from: number, to: number)
			rail(site, Vector3.new(from, TIER, guard), Vector3.new(to, TIER, guard))
		end
		guardTier(x1 + WALL, top)
		guardTier(top + 5, x2 - 24)
		guardTier(x2 - 18, x2 - WALL)
	end

	local north, south = z1 + WALL + CELL_DEPTH + WALKWAY, z2 - WALL - CELL_DEPTH - WALKWAY
	box(
		site,
		"TierBridge",
		Vector3.new(x2 - 21, TIER - 0.5, (north + south) / 2),
		Vector3.new(6, 1, south - north),
		STEEL,
		Enum.Material.DiamondPlate
	)
	for _, side in { -1, 1 } do
		local x = x2 - 21 + side * 2.85
		rail(site, Vector3.new(x, TIER, north), Vector3.new(x, TIER, south))
	end
	for index = 0, 3 do
		put(site, "CafeteriaTable", x1 + 54 + index * 20, -3530 + (index % 2 * 2 - 1) * 7, 0)
	end
	put(site, "PayPhones", x1 + 4.6, -3541, -90)
	put(site, "AdminConsole", x2 - 8, -3541, 90)
	put(site, "Study_OfficeChair", x2 - 4.6, -3541, 90)
	for index = 0, 3 do
		hangLamp(site, x1 + 20 + index * 37, -3530, HEIGHT)
	end
	for _, z in { z1 + WALL + 15, z2 - WALL - 15 } do
		for index = 0, 4 do
			panelLamp(site, x1 + 15 + index * 30, z, TIER - 1)
		end
	end
	for index = 0, 2 do
		put(site, "Skylight", x1 + 35 + index * 40, -3530, 0, HEIGHT + 1.5)
		put(site, "RoofAC", x1 + 35 + index * 40, -3552, 0, HEIGHT + 1.5)
	end
	label(
		site,
		`CELL BLOCK {letter}`,
		Vector3.new(x1 + 75, 20, z2 + 0.3),
		Vector2.new(34, 4.4),
		Vector3.zAxis
	)
	return site
end

local function buildCafeteria(level: number): Site
	local site = Module.createSite("PrisonCafeteria", level)
	local spec: Shell = {
		X1 = 2840,
		X2 = 2960,
		Z1 = -3633,
		-- Just clear of the wings, whose outer walls close this side.
		Z2 = -3565.1,
		Height = 17,
		North = { Openings = { door(2930) }, Windows = true },
		West = { Openings = { door(-3585) } },
		East = { Openings = { door(-3585) } },
		WindowBottom = 5,
		WindowTop = 11,
	}
	shell(site, spec)
	dressRoof(site, spec)
	markRoom(site, "Cafeteria", 2842, 2958, -3608, -3566)
	markRoom(site, "Kitchen", 2842, 2958, -3632, -3611)
	for _, x in { 2856, 2872, 2888, 2912, 2928, 2944 } do
		for _, z in { -3574, -3596 } do
			put(site, "CafeteriaTable", x, z, 0)
		end
	end
	-- The serving hatch runs most of the kitchen's width.
	local hatch: Opening = { At = 2890, Width = 50, Bottom = 3.2, Top = 8, Fill = "Gap" }
	divide(site, 2841.5, -3610, 2958.5, -3610, 17, { hatch, door(2936) })
	box(
		site,
		"ServingCounter",
		Vector3.new(2890, 3.2, -3609),
		Vector3.new(50, 0.4, 4),
		STEEL,
		Enum.Material.Metal
	)
	label(site, "Serving Line", Vector3.new(2890, 10, -3609.3), Vector2.new(16, 2), Vector3.zAxis)
	for index = 0, 3 do
		put(site, "IndustrialStove", 2860 + index * 6, -3629.5, 180)
	end
	for index = 0, 2 do
		put(site, "HeatingGrill", 2888 + index * 4, -3629.8, 180)
	end
	put(site, "Washbasin", 2904, -3629.5, 180)
	for index = 0, 2 do
		put(site, "Metal Shelf", 2943.5 + index * 5.8, -3630, 180)
	end
	for index = 0, 2 do
		put(site, "ShopCounter", 2868 + index * 12, -3620, 0)
	end
	put(site, "TrashCan", 2952, -3568, 0)
	put(site, "TrashCan", 2848, -3568, 0)
	light(site, 2842, 2958, -3608, -3566, 17)
	light(site, 2842, 2958, -3632, -3611, 17)
	return site
end

-- New arrivals come in from the vehicle court on the south side, and go on north.
local function buildIntake(level: number): Site
	local site = Module.createSite("IntakeAndRelease", level)
	local spec: Shell = {
		X1 = 3030,
		X2 = 3180,
		Z1 = -3486,
		Z2 = -3444,
		Height = 16,
		South = { Openings = { gap(3090, 12), door(3054), door(3160) }, Windows = true },
		North = { Openings = { door(3090) }, Windows = true },
		West = { Windows = true },
		East = {},
	}
	shell(site, spec)
	dressRoof(site, spec)
	label(
		site,
		"INTAKE AND RELEASE",
		Vector3.new(3090, 13, -3443.6),
		Vector2.new(30, 3),
		Vector3.zAxis
	)
	divide(site, 3072, -3484.5, 3072, -3445.5, 16, { door(-3456), door(-3476) })
	divide(site, 3112, -3484.5, 3112, -3445.5, 16, { door(-3456), door(-3474) })
	divide(site, 3112.4, -3465, 3178.5, -3465, 16, { door(3146) })
	divide(site, 3031.5, -3466, 3071.6, -3466, 16, { door(3040) })
	markRoom(site, "IntakeHall", 3073, 3111, -3484, -3446)
	markRoom(site, "ReleaseLobby", 3032, 3071, -3465, -3446)
	markRoom(site, "PropertyStorage", 3032, 3071, -3484, -3467)
	markRoom(site, "Processing", 3113, 3178, -3464, -3446)
	markRoom(site, "HoldingCells", 3113, 3178, -3484, -3466)

	for index = 0, 2 do
		put(site, "ShopCounter", 3101 + index * 0.1, -3470 - index * 4.8, 90)
	end
	put(site, "Study_OfficeChair", 3105, -3475, 90)
	put(site, "MetalDetector", 3090, -3450, 180)
	put(site, "WoodBench", 3075, -3466, -90)
	put(site, "AdminConsole", 3080, -3482, 180)
	for _, x in { 3055, 3064 } do
		put(site, "WoodBench", x, -3463.8, 180)
	end
	put(site, "ShopCounter", 3036, -3457, -90)
	put(site, "ShopCounter", 3036, -3452.2, -90)
	label(site, "Release", Vector3.new(3054, 11, -3443.6), Vector2.new(10, 1.8), Vector3.zAxis)
	for index = 0, 3 do
		put(site, "Metal Shelf", 3048 + index * 6, -3483, 180)
	end
	put(site, "BoxOpenA", 3036, -3481, 0)
	put(site, "PackingDesk", 3060, -3468.2, 0)

	-- Processing: fingerprints, photographs, and issued clothes.
	desk(site, 3124, -3452.5, 0)
	desk(site, 3138, -3452.5, 0)
	box(site, "PhotoWall", Vector3.new(3168, 5, -3464.4), Vector3.new(8, 8, 0.2), PALE)
	for index = 0, 5 do
		box(
			site,
			"HeightLine",
			Vector3.new(3168, 3 + index, -3464.25),
			Vector3.new(8, 0.08, 0.12),
			DARK
		)
	end
	put(site, "CorkBoard", 3120, -3464.3, 180, 5)
	put(site, "Metal Shelf", 3176.8, -3452, 90)

	-- Holding cells open off a short passage.
	for index = 0, 3 do
		local x = 3120 + index * 14
		put(site, "WoodBench", x, -3482.5, 180)
		put(site, "CellBars", x - 4.3, -3475.5, 0)
		put(site, "CellBars", x + 4.3, -3475.5, 0)
		put(site, "CellBars", x - 4.2, -3474.9, 0)
		for _, edge in { -7, 7 } do
			if edge == 7 or index > 0 then
				divide(site, x + edge, -3484.5, x + edge, -3475, 16)
			end
		end
		box(site, "CellHeader", Vector3.new(x, 12.3, -3475.5), Vector3.new(14, 7.4, 0.6), NAVY)
	end
	light(site, 3073, 3111, -3484, -3446, 16)
	light(site, 3032, 3071, -3465, -3446, 16)
	light(site, 3032, 3071, -3484, -3467, 16)
	light(site, 3113, 3178, -3464, -3446, 16)
	light(site, 3113, 3178, -3484, -3466, 16)
	return site
end

local function buildMedical(level: number): Site
	local site = Module.createSite("PrisonMedical", level)
	local spec: Shell = {
		X1 = 3098,
		X2 = 3180,
		Z1 = -3580,
		Z2 = -3504,
		Height = 15,
		North = { Windows = true },
		South = { Windows = true },
		East = { Windows = true },
		West = { Openings = { door(-3530) }, Windows = true },
	}
	shell(site, spec)
	dressRoof(site, spec)
	label(site, "MEDICAL", Vector3.new(3097.4, 12, -3530), Vector2.new(14, 2.6), -Vector3.xAxis)
	divide(site, 3122, -3578.5, 3122, -3505.5, 15, { door(-3530), door(-3566) })
	divide(site, 3122.4, -3550, 3178.5, -3550, 15, { door(3136) })
	markRoom(site, "MedicalReception", 3100, 3121, -3579, -3505)
	markRoom(site, "Infirmary", 3123, 3178, -3549, -3505)
	markRoom(site, "ExamRoom", 3123, 3178, -3579, -3551)
	coverFloor(site, 3099.5, 3178.5, -3578.5, -3505.5, TILE)
	for _, z in { -3518, -3512 } do
		put(site, "ShopCounter", 3112, z + 0.6, 90)
	end
	put(site, "Study_OfficeChair", 3116, -3515, 90)
	for _, z in { -3548, -3558 } do
		put(site, "WoodBench", 3101.5, z, -90)
	end
	for index = 0, 3 do
		put(site, "MedicalBed", 3134 + index * 12, -3511, 0)
		put(site, "MedicalBed", 3146 + index * 9, -3544, 180)
	end
	for _, x in { 3128, 3140 } do
		put(site, "FirstAidCabinet", x, -3507, 0, 3.4)
	end
	put(site, "MedicalBed", 3150, -3566, 90)
	put(site, "FirstAidCabinet", 3160, -3577.2, 180, 3.4)
	put(site, "Washbasin", 3150, -3576.4, 180)
	desk(site, 3170, -3560, 90)
	put(site, "Metal Shelf", 3128, -3577, 180)
	light(site, 3100, 3121, -3579, -3505, 15)
	light(site, 3123, 3178, -3549, -3505, 15)
	light(site, 3123, 3178, -3579, -3551, 15)
	return site
end

-- Eight single cells behind solid doors, off one passage.
local function buildSegregation(level: number): Site
	local site = Module.createSite("SegregationUnit", level)
	local spec: Shell = {
		X1 = 2622,
		X2 = 2706,
		Z1 = -3564,
		Z2 = -3496,
		Height = 13,
		East = { Openings = { door(-3530) } },
		West = { Windows = true },
		North = {},
		South = {},
	}
	shell(site, spec)
	dressRoof(site, spec)
	label(site, "SEGREGATION", Vector3.new(2706.6, 10.6, -3530), Vector2.new(15, 2), Vector3.xAxis)
	markRoom(site, "SegregationPassage", 2624, 2704, -3542, -3518)
	for _, side in { -1, 1 } do
		local front = -3530 + side * 12
		local back = -3530 + side * 32.5
		local doors = {}
		for index = 0, 3 do
			local x = 2633 + index * 18
			table.insert(doors, door(x - 3))
			put(site, "PrisonBunk", x - 5, back - side * 3.6, 90)
			put(site, "SteelToilet", x + 5, back - side * 2, if side < 0 then 180 else 0)
			if index > 0 then
				divide(site, x - 9, math.min(front, back), x - 9, math.max(front, back), 13)
			end
			local zone = markRoom(
				site,
				"Cell",
				x - 8.4,
				x + 8.4,
				math.min(front, back),
				math.max(front, back)
			)
			local number = (if side < 0 then 0 else 4) + index + 1
			zone:SetAttribute("CellId", `S-10{number}`)
		end
		divide(site, 2623.5, front, 2704.5, front, 13, doors)
	end
	desk(site, 2630, -3530, -90)
	light(site, 2624, 2704, -3542, -3518, 13)
	light(site, 2624, 2704, -3562, -3543, 13)
	light(site, 2624, 2704, -3517, -3498, 13)
	return site
end

local function buildEducation(level: number): Site
	local site = Module.createSite("EducationAndLibrary", level)
	local spec: Shell = {
		X1 = 2650,
		X2 = 2770,
		Z1 = -3474,
		Z2 = -3424,
		Height = 14,
		North = { Openings = { door(2735) }, Windows = true },
		South = { Windows = true },
		East = { Openings = { door(-3449) }, Windows = true },
		West = { Windows = true },
	}
	shell(site, spec)
	dressRoof(site, spec)
	label(
		site,
		"Education and Library",
		Vector3.new(2770.6, 11.6, -3449),
		Vector2.new(20, 2),
		Vector3.xAxis
	)
	divide(site, 2712, -3472.5, 2712, -3425.5, 14, { door(-3449) })
	markRoom(site, "Library", 2713, 2768, -3472, -3426)
	markRoom(site, "Classroom", 2652, 2711, -3472, -3426)
	for row = 0, 2 do
		for index = 0, 3 do
			put(site, "Furniture_Bookshelf_A", 2719 + index * 5.2, -3463 + row * 9, 180)
		end
	end
	for _, z in { -3462, -3434 } do
		WorldArchitecture.diningTable(site, Vector3.new(2752, 0.1, z))
	end
	put(site, "ShopCounter", 2744, -3428, 0)
	put(site, "ChalkBoard", 2652, -3449, -90, 4.5)
	desk(site, 2660, -3440, -90)
	for _, x in { 2674, 2684, 2694 } do
		for _, z in { -3464, -3454, -3444, -3434 } do
			put(site, "Furniture_Study_Desk", x, z, -90)
			put(site, "Kitchen_DiningChair", x + 3.6, z, 90)
		end
	end
	light(site, 2713, 2768, -3472, -3426, 14)
	light(site, 2652, 2711, -3472, -3426, 14)
	return site
end

local function buildWorkshop(level: number): Site
	local site = Module.createSite("WorkshopAndLaundry", level)
	local spec: Shell = {
		X1 = 3010,
		X2 = 3140,
		Z1 = -3698,
		Z2 = -3640,
		Height = 17,
		South = { Openings = { door(3040), gap(3110, 14, 12) }, Windows = true },
		North = { Windows = true },
		East = { Windows = true },
		West = { Windows = true },
		WindowBottom = 6,
		WindowTop = 12,
	}
	shell(site, spec)
	dressRoof(site, spec)
	label(site, "Workshop", Vector3.new(3110, 14.6, -3639.6), Vector2.new(16, 2.4), Vector3.zAxis)
	label(site, "Laundry", Vector3.new(3040, 11, -3639.6), Vector2.new(12, 2), Vector3.zAxis)
	divide(site, 3070, -3696.5, 3070, -3641.5, 17, { door(-3660) })
	markRoom(site, "Laundry", 3012, 3069, -3696, -3642)
	markRoom(site, "Workshop", 3071, 3138, -3696, -3642)
	for index = 0, 9 do
		put(site, "WashingMachine", 3018 + index * 4.6, -3694.6, 180)
		if index < 8 then
			put(site, "WashingMachine", 3020 + index * 4.6, -3676, 180)
		end
	end
	for _, x in { 3024, 3036, 3048 } do
		put(site, "PackingDesk", x, -3662, 0)
	end
	for _, x in { 3016, 3060 } do
		put(site, "Metal Shelf", x, -3643.2, 0)
	end
	for _, x in { 3080, 3094, 3108 } do
		put(site, "CraftBench", x, -3670, 0)
		put(site, "CraftBench", x, -3684, 180)
	end
	for index = 0, 4 do
		put(site, "Metal Shelf", 3080 + index * 7, -3695, 180)
	end
	put(site, "Pallet", 3134, -3690, 0)
	put(site, "CargoCrate", 3134, -3690, 0, 1.5)
	put(site, "Pallet", 3134, -3680, 0)
	put(site, "StreetBarrel", 3136, -3672, 0)
	put(site, "Forklift", 3128, -3656, 0)
	light(site, 3012, 3069, -3696, -3642, 17)
	light(site, 3071, 3138, -3696, -3642, 17)
	return site
end

type Hall = { Id: string, Use: string, Build: (level: number) -> Site }

Module.Halls = {
	{ Id = "PRI-001", Use = "PrisonAdministration", Build = buildAdministration },
	{ Id = "PRI-002", Use = "PrisonControl", Build = buildControl },
	{
		Id = "PRI-003",
		Use = "CellBlock",
		Build = function(level: number): Site
			return buildCellBlock(level, "A", 2726)
		end,
	},
	{
		Id = "PRI-004",
		Use = "CellBlock",
		Build = function(level: number): Site
			return buildCellBlock(level, "B", 2924)
		end,
	},
	{ Id = "PRI-005", Use = "PrisonCafeteria", Build = buildCafeteria },
	{ Id = "PRI-006", Use = "PrisonIntake", Build = buildIntake },
	{ Id = "PRI-007", Use = "PrisonMedical", Build = buildMedical },
	{ Id = "PRI-008", Use = "PrisonSegregation", Build = buildSegregation },
	{ Id = "PRI-009", Use = "PrisonEducation", Build = buildEducation },
	{ Id = "PRI-010", Use = "PrisonWorkshop", Build = buildWorkshop },
} :: { Hall }

return Module

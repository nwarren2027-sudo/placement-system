--!strict

--[[
	Rooms that building interiors are put together from. Every room is laid out the
	same way: its middle is the origin, its door is in the -Z wall at DoorX, and its
	floor is at Y 0. A room type is written once and fits any building.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldPrisonHalls = require("./WorldPrisonHalls")
const WorldProps = require("./WorldProps")

export type Room = {
	Frame: CFrame,
	-- The clear space between the walls.
	Width: number,
	Depth: number,
	Height: number,
	DoorX: number,
	Model: Model,
	Base: number,
	Gap: number,
	Walk: number,
	WalkDrop: number,
}
export type Fit = (room: Room) -> ()
export type RoomSpec = {
	Name: string,
	Share: number,
	Fit: Fit,
	Floor: string?,
	-- What stands in the front wall: a plain doorway if this is missing.
	Front: ("Bars" | "Vault" | "Hatch" | "Open")?,
}

local rgb = Color3.fromRGB

const WALL_COLOR = rgb(232, 226, 214)
const CREAM = rgb(250, 244, 228)
const DARK = rgb(44, 48, 54)
const NAVY = rgb(34, 54, 92)
const WHITE = rgb(242, 242, 238)
const THICKNESS = 0.6
const FLOOR_TOP = 0.2
const DOORWAY, DOOR_HEIGHT = 5.6, 8.6
const LOW_CEILING = 12
const FLOORS = {
	Carpet = { rgb(92, 104, 122), Enum.Material.Carpet },
	Concrete = { rgb(132, 132, 130), Enum.Material.Concrete },
	Marble = { rgb(226, 222, 212), Enum.Material.Marble },
	Tile = { rgb(206, 214, 214), Enum.Material.CeramicTiles },
	Wood = { rgb(150, 112, 78), Enum.Material.WoodPlanks },
} :: { [string]: { any } }

local box = WorldArchitecture.box

local Module = {}

-- Rooms inside a tall hall get a ceiling of their own. Others reach the real one.
local function hasOwnCeiling(room: Room): boolean
	return room.Height > LOW_CEILING + 4
end

local function getWallHeight(room: Room): number
	return if hasOwnCeiling(room) then LOW_CEILING else room.Height
end

local function put(
	room: Room,
	name: string,
	x: number,
	z: number,
	degrees: number,
	height: number?
): Model
	local spot = CFrame.new(x, FLOOR_TOP + (height or 0), z)
		* CFrame.Angles(0, math.rad(degrees), 0)
	return WorldProps.place(name, room.Frame * spot, room.Model)
end
Module.put = put

-- Something flat on a wall or the floor that players pass through.
local function decorate(part: BasePart)
	part.CanCollide = false
	part.CanTouch = false
	part.CastShadow = false
end
Module.decorate = decorate

--[[
	Repeats a prop along the back wall, pitch studs apart, from x1 to x2.
]]
local function lineBack(
	room: Room,
	name: string,
	pitch: number,
	inset: number,
	x1: number?,
	x2: number?
)
	local from, to = x1 or -room.Width / 2, x2 or room.Width / 2
	local count = (to - from) // pitch
	for index = 1, count do
		local x = (from + to) / 2 + (index - (count + 1) / 2) * pitch
		put(room, name, x, room.Depth / 2 - inset, 0)
	end
end
Module.lineBack = lineBack

--[[
	Repeats a prop along a side wall, facing in. side is -1 for the left wall.
]]
local function lineSide(
	room: Room,
	side: number,
	name: string,
	pitch: number,
	inset: number,
	z1: number?,
	z2: number?
)
	local from, to = z1 or -room.Depth / 2, z2 or room.Depth / 2
	local count = (to - from) // pitch
	for index = 1, count do
		local z = (from + to) / 2 + (index - (count + 1) / 2) * pitch
		put(room, name, side * (room.Width / 2 - inset), z, side * 90)
	end
end
Module.lineSide = lineSide

local function layFloor(room: Room, floor: string)
	local finish = FLOORS[floor]
	local slab = box(
		room,
		"ZoneFloor",
		Vector3.new(0, FLOOR_TOP / 2, 0),
		Vector3.new(room.Width, FLOOR_TOP, room.Depth),
		finish[1],
		finish[2]
	)
	slab.CastShadow = false
end
Module.layFloor = layFloor

-- An unseen box that later gameplay can use to tell which room a player is in.
local function markZone(room: Room, name: string)
	local height = getWallHeight(room)
	local zone = box(
		room,
		"RoomZone",
		Vector3.new(0, height / 2, 0),
		Vector3.new(room.Width, height, room.Depth),
		NAVY
	)
	decorate(zone)
	zone.Transparency = 1
	zone.CanQuery = false
	zone:SetAttribute("Room", name)
end
Module.markZone = markZone

--[[
	A part of a room, as a room of its own. The corners are in the big room's space.
]]
local function carve(room: Room, x1: number, x2: number, z1: number, z2: number): Room
	local part = table.clone(room)
	part.Frame = room.Frame * CFrame.new((x1 + x2) / 2, 0, (z1 + z2) / 2)
	part.Width = x2 - x1
	part.Depth = z2 - z1
	part.DoorX = math.clamp(room.DoorX - (x1 + x2) / 2, -part.Width / 2, part.Width / 2)
	return part
end
Module.carve = carve

--[[
	The same room seen with one of its side walls at the back.
]]
local function turn(room: Room, side: number): Room
	local view = table.clone(room)
	view.Frame = room.Frame * CFrame.Angles(0, side * math.pi / 2, 0)
	view.Width, view.Depth = room.Depth, room.Width
	view.DoorX = 0
	return view
end

local function buildWall(
	room: Room,
	from: Vector3,
	to: Vector3,
	height: number,
	openings: { WorldPrisonHalls.Opening }?
)
	WorldPrisonHalls.wall(room, from, to, height, THICKNESS, WALL_COLOR, openings)
end

-- Posters, curtains, and counters that close off part of a room.
local function panel(room: Room, center: Vector3, size: Vector3, color: Color3): Part
	local part = box(room, "Panel", center + Vector3.yAxis * FLOOR_TOP, size, color)
	part.CastShadow = false
	return part
end
Module.panel = panel

--[[
	A flat lamp on the ceiling, bright enough to reach the floor of a tall hall.
]]
function Module.light(room: Room, x: number, z: number)
	local lamp = box(
		room,
		"PanelLamp",
		Vector3.new(x, room.Height - 0.15, z),
		Vector3.new(6, 0.3, 1.2),
		rgb(255, 246, 228),
		Enum.Material.Neon
	)
	decorate(lamp)
	local glow = Instance.new("SurfaceLight")
	glow.Face = Enum.NormalId.Bottom
	glow.Angle = 150
	glow.Range = math.max(room.Height * 1.7, 22)
	glow.Brightness = 0.7
	glow.Parent = lamp
end

local function addRoom(room: Room, spec: RoomSpec)
	local height = getWallHeight(room)
	layFloor(room, spec.Floor or "Tile")
	markZone(room, spec.Name)
	if hasOwnCeiling(room) then
		box(
			room,
			"RoomCeiling",
			Vector3.new(0, height + 0.2, 0),
			Vector3.new(room.Width + THICKNESS, 0.4, room.Depth + THICKNESS),
			WALL_COLOR
		)
	end
	room.Height = height
	Module.light(room, 0, 0)
	spec.Fit(room)
end

--[[
	A row of rooms along the back wall from x1 to x2, reaching this deep. Their doors
	face the front, and stay within doorReach of the middle when side rooms would
	block the ones at the ends.
]]
local function addBackRooms(
	room: Room,
	x1: number,
	x2: number,
	depth: number,
	specs: { RoomSpec },
	doorReach: number?
)
	local height = getWallHeight(room)
	local back = room.Depth / 2
	local front = back - depth
	local total = 0
	for _, spec in specs do
		total += spec.Share
	end
	local openings: { WorldPrisonHalls.Opening } = {}
	local x = x1
	for index, spec in specs do
		local width = (x2 - x1) * spec.Share / total
		local middle = x + width / 2
		local doorway = math.min(DOORWAY, width - 1.6)
		local low = if index == 1 and x1 <= -room.Width / 2 then 0 else THICKNESS / 2
		local high = if index == #specs and x2 >= room.Width / 2 then 0 else THICKNESS / 2
		local own = carve(room, x + low, x + width - high, front + THICKNESS / 2, back)
		local limit = doorReach or math.huge
		own.DoorX = math.clamp(middle, -limit, limit) - middle
		if spec.Front == "Open" then
			table.insert(openings, WorldPrisonHalls.gap(middle, width - THICKNESS, height))
		elseif spec.Front == "Hatch" then
			-- The door goes to one side, and a serving hatch takes up the rest.
			local hatch = math.min(width * 0.45, 12)
			own.DoorX = -width / 2 + doorway / 2 + 1.2
			table.insert(openings, WorldPrisonHalls.gap(middle + own.DoorX, doorway, DOOR_HEIGHT))
			table.insert(openings, {
				At = middle + width / 2 - hatch / 2 - 1.2,
				Width = hatch,
				Bottom = 3.4,
				Top = 7.6,
				Fill = "Gap",
			})
		elseif spec.Front == "Bars" then
			-- The sliding half of the bars stands open.
			table.insert(openings, WorldPrisonHalls.gap(middle, width - 1, DOOR_HEIGHT))
			for _, side in { -1, 1 } do
				local reach = (width - 1) / 2
				for bar = DOORWAY / 2, reach, 0.9 do
					local post = Vector3.new(side * bar, DOOR_HEIGHT / 2, -own.Depth / 2)
					box(
						own,
						"CellBar",
						post,
						Vector3.new(0.25, DOOR_HEIGHT, 0.25),
						DARK,
						Enum.Material.Metal
					)
				end
			end
		else
			table.insert(openings, WorldPrisonHalls.gap(middle + own.DoorX, doorway, DOOR_HEIGHT))
		end
		addRoom(own, spec)
		if spec.Front ~= "Open" and room.Height >= LOW_CEILING + 1.5 then
			local board = Vector3.new(middle + own.DoorX, DOOR_HEIGHT + 1.5, front - 0.55)
			local size = Vector2.new(math.min(width - 1, 7), 1.3)
			WorldArchitecture.sign(room, spec.Name, board, size, NAVY, CREAM)
		end
		if index < #specs then
			local edge = x + width
			buildWall(room, Vector3.new(edge, 0, front), Vector3.new(edge, 0, back), height)
		end
		x += width
	end
	buildWall(room, Vector3.new(x1, 0, front), Vector3.new(x2, 0, front), height, openings)
	for _, edge in { x1, x2 } do
		if math.abs(edge) < room.Width / 2 - 1 then
			buildWall(room, Vector3.new(edge, 0, front), Vector3.new(edge, 0, back), height)
		end
	end
end
Module.addBackRooms = addBackRooms

--[[
	The same along a side wall, from z1 near the front to z2 near the back.
]]
function Module.addSideRooms(
	room: Room,
	side: number,
	z1: number,
	z2: number,
	depth: number,
	specs: { RoomSpec }
)
	local view = turn(room, side)
	if side < 0 then
		addBackRooms(view, z1, z2, depth, specs)
	else
		-- Seen from the left, the right wall runs the other way.
		local flipped = {}
		for index = #specs, 1, -1 do
			table.insert(flipped, specs[index])
		end
		addBackRooms(view, -z2, -z1, depth, flipped)
	end
end

--[[
	A wall along Z from z1 to z2, with a wide way through it at gapZ.
]]
function Module.addDivider(room: Room, x: number, z1: number, z2: number, gapZ: number)
	local way = WorldPrisonHalls.gap(gapZ, 8, DOOR_HEIGHT)
	buildWall(room, Vector3.new(x, 0, z1), Vector3.new(x, 0, z2), getWallHeight(room), { way })
end

local function addDesk(room: Room, x: number, z: number, degrees: number, hasComputer: boolean?)
	local turned = math.rad(degrees)
	put(room, "Furniture_Study_Desk", x, z, degrees)
	put(room, "Study_OfficeChair", x + math.sin(turned) * 3.2, z + math.cos(turned) * 3.2, degrees)
	if hasComputer ~= false then
		put(room, "Computer", x, z, degrees, 3)
	end
end
Module.addDesk = addDesk

local function addTable(room: Room, x: number, z: number)
	put(room, "CafeTable", x, z, 0)
	put(room, "Kitchen_DiningChair", x - 3, z, -90)
	put(room, "Kitchen_DiningChair", x + 3, z, 90)
end
Module.addTable = addTable

--[[
	A counter along X with its front to -Z, and a till on it.
]]
local function addCounter(room: Room, x: number, z: number, sections: number, degrees: number?)
	local turned = CFrame.Angles(0, math.rad(degrees or 0), 0)
	for index = 1, sections do
		local offset = turned * Vector3.new((index - (sections + 1) / 2) * 4.8, 0, 0)
		put(room, "ShopCounter", x + offset.X, z + offset.Z, degrees or 0)
	end
	put(room, "CashRegister", x, z, degrees or 0, 3.2)
end
Module.addCounter = addCounter

-- Room types -----------------------------------------------------------------

function Module.office(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	addDesk(room, 0, z - 5.4, 0)
	put(room, "FilingCabinet", x - 1.6, z - 1.5, 0)
	if room.Width > 13 then
		put(room, "FilingCabinet", x - 4, z - 1.5, 0)
		put(room, "HousePlant", -x + 2, z - 2, 0)
	end
	put(room, "ArtCoast", 0, z - 0.25, 0, 5)
	if room.Depth > 15 then
		put(room, "Kitchen_DiningChair", -2, z - 9.4, 180)
		put(room, "Kitchen_DiningChair", 2, z - 9.4, 180)
		put(room, "Furniture_Bookshelf_A", -x + 1, z - 7.5, -90)
	end
end

function Module.staffRoom(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	put(room, "Fridge", x - 2.1, z - 1.9, 0)
	put(room, "ShopCounter", x - 7, z - 1, 0)
	put(room, "CoffeeMachine", x - 7, z - 1, 0, 3.2)
	addTable(room, -x + 4.3, z - 3.4)
	put(room, "CorkBoard", -x + 4.3, z - 0.3, 0, 5)
end

function Module.storage(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	lineBack(room, "Metal Shelf", 6, 1.4)
	for index, name in { "BoxSmall", "BoxFlat", "BoxOpenA" } do
		local spot = -z + 1.8 + (index - 1) * 2.6
		if spot < z - 4.5 then
			put(room, name, x - 1.8, spot, index * 8)
		end
	end
	if room.Width > 13 then
		put(room, "Furniture_Ladder", -x + 1, 0, -90)
	end
end

function Module.restroom(room: Room)
	const STALL = 4.6
	local x, z = room.Width / 2, room.Depth / 2
	put(room, "Washbasin", -x + 1.8, -z + 3.2, -90)
	if room.Width < STALL * 2 then
		put(room, "Toilet", x - 2.2, z - 1.9, 0)
		return
	end
	local stalls = math.min(room.Width // STALL, 4)
	for index = 1, stalls do
		local middle = x - (index - 0.5) * STALL
		put(room, "Toilet", middle, z - 1.9, 0)
		panel(
			room,
			Vector3.new(middle - STALL / 2, 3.6, z - 2.6),
			Vector3.new(0.25, 6, 5.2),
			rgb(120, 148, 150)
		)
	end
end

function Module.vault(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	for _, side in { -1, 1 } do
		-- Banks of safe-deposit boxes.
		local wall = Vector3.new(side * (x - 0.8), 4, 1)
		box(
			room,
			"DepositBoxes",
			wall,
			Vector3.new(1.6, 7.6, room.Depth - 4),
			rgb(150, 156, 162),
			Enum.Material.DiamondPlate
		)
	end
	lineBack(room, "Metal Shelf", 6, 1.4, -x + 2, x - 2)
	put(room, "Furniture_Study_Desk", 0, 0.5, 0)
	put(room, "VaultDoor", -DOORWAY / 2 - 4.4, -z - 1.8, 0)
end

function Module.kitchen(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	put(room, "Fridge", -x + 2.2, z - 1.9, 0)
	put(room, "KitchenSink", -x + 7.6, z - 1.8, 0)
	local count = (room.Width - 12) // 4.8
	for index = 1, count do
		local spot = -x + 8.6 + index * 4.8
		if index % 3 == 2 then
			put(room, "ShopCounter", spot, z - 1.6, 0)
			put(room, "Fryer", spot, z - 1.6, 0, 3.2)
		else
			put(room, "IndustrialStove", spot, z - 2, 0)
		end
	end
	-- Beside the hatch, where plates go out.
	if room.Depth > 12 then
		for index = 1, (room.Width * 0.4) // 4.8 do
			put(room, "ShopCounter", x - 1 - index * 4.8 + 2.4, -z + 1.2, 180)
		end
		put(room, "HeatingGrill", x - 4, -z + 1.2, 180, 3.2)
	end
	if room.Depth > 15 then
		put(room, "ShopCounter", 2, 0, 0)
		put(room, "ShopCounter", -2.8, 0, 0)
	end
end

function Module.fittingRooms(room: Room)
	const STALL = 5.4
	local x, z = room.Width / 2, room.Depth / 2
	local stalls = room.Width // STALL
	for index = 1, stalls do
		local middle = (index - (stalls + 1) / 2) * STALL
		for _, side in { -1, 1 } do
			if side == -1 or index == stalls then
				panel(
					room,
					Vector3.new(middle + side * STALL / 2, 4, z - 2.5),
					Vector3.new(0.25, 8, 5),
					WHITE
				)
			end
		end
		local curtain = panel(
			room,
			Vector3.new(middle - 1.5, 4.2, z - 5),
			Vector3.new(2, 7, 0.3),
			rgb(128, 52, 62)
		)
		curtain.Material = Enum.Material.Fabric
		decorate(curtain)
		local mirror =
			panel(room, Vector3.new(middle, 4.4, z - 0.15), Vector3.new(2.4, 6, 0.2), WHITE)
		mirror.Material = Enum.Material.Glass
		mirror.Reflectance = 0.6
		decorate(mirror)
	end
	put(room, "Furniture_FloorCoatRack", x - 1.8, -z + 1.8, 0)
end

function Module.workshop(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	put(room, "CraftBench", -x + 3.4, z - 2.2, 0)
	put(room, "Kitchen_BarStool", -x + 3.4, z - 5.4, 180)
	if room.Width > 12 then
		put(room, "FilingCabinet", x - 1.6, z - 1.5, 0)
	end
	put(room, "CorkBoard", x - 4.4, z - 0.3, 0, 5)
end

function Module.interview(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	addTable(room, 0, z * 0.3)
	local mirror = panel(
		room,
		Vector3.new(-x + 0.15, 5, 0),
		Vector3.new(0.2, 3.6, room.Depth * 0.6),
		rgb(40, 48, 56)
	)
	mirror.Material = Enum.Material.Glass
	mirror.Reflectance = 0.35
	put(room, "FilingCabinet", x - 1.5, z - 1.5, 0)
end

function Module.holdingCell(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	put(room, "PrisonBunk", -x + 3.6, z - 2.2, 0)
	put(room, "SteelToilet", x - 1.8, z - 2, 0)
end

function Module.evidence(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	lineBack(room, "Metal Shelf", 6, 1.4)
	put(room, "BoxFlat", -x + 1.6, 0, 0)
	put(room, "BoxSmall", -x + 1.6, 0, 20, 1.4)
	put(room, "CorkBoard", -x + 0.3, -z + 4, -90, 5)
	put(room, "ShopCounter", x - 1.2, -z + 3.2, 90)
end

function Module.lockerRoom(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	local count = (room.Depth - 2) // 2.8
	for index = 1, count do
		for _, side in { -1, 1 } do
			put(room, "LockerDoor", side * (x - 0.2), z - index * 2.8 + 1.2, 0)
		end
	end
	put(room, "WoodBench", 0, z - 3, 0)
end

function Module.briefing(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	put(room, "ChalkBoard", 0, z - 0.2, 0, 4.4)
	put(room, "CorkBoard", -6.5, z - 0.3, 0, 4.4)
	put(room, "ShopCounter", 0, z - 3, 0)
	for row = 0, (room.Depth - 14) // 4 do
		for seat = 1, math.min((x - 4) // 3, 4) do
			for _, side in { -1, 1 } do
				put(room, "Kitchen_DiningChair", side * (1 + seat * 3), z - 7.5 - row * 4, 180)
			end
		end
	end
end

function Module.ward(room: Room)
	const PITCH = 9
	local x, z = room.Width / 2, room.Depth / 2
	local beds = math.max(room.Width // PITCH, 1)
	for index = 1, beds do
		local middle = (index - (beds + 1) / 2) * PITCH
		put(room, "MedicalBed", middle, z - 4.2, 0)
		put(room, "IVStand", middle + 3, z - 1.6, 0)
		if index > 1 then
			local curtain = panel(
				room,
				Vector3.new(middle - PITCH / 2, 4, z - 4),
				Vector3.new(0.2, 7, 7.6),
				rgb(152, 200, 204)
			)
			curtain.Material = Enum.Material.Fabric
		end
	end
	put(room, "Washbasin", -x + 1.8, -z + 2.4, -90)
end

function Module.examRoom(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	put(room, "MedicalBed", -x + 2.6, z - 4.2, 0)
	put(room, "FirstAidCabinet", 0.6, z - 1, 0, 3.4)
	put(room, "Washbasin", x - 1.9, z - 2.2, 90)
	put(room, "Kitchen_BarStool", x - 2, -z + 2.4, 90)
end

function Module.surgery(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	put(room, "MedicalBed", 0, 1, 0)
	put(room, "IVStand", 3.4, 3, 0)
	put(room, "CeilingLight", 0, 1, 0, room.Height - 5.4)
	for _, side in { -1, 1 } do
		put(room, "ShopCounter", side * (x - 1.2), z - 3.5, side * 90)
		put(room, "FirstAidCabinet", side * (x - 1), z - 3.5, side * 90, 4.6)
	end
	put(room, "Washbasin", 0, z - 1.9, 0)
end

function Module.pharmacy(room: Room)
	lineBack(room, "ShopShelfA", 5, 1.5)
	put(room, "ShopCounter", -room.Width / 2 + 1.2, 0, -90)
	put(room, "FirstAidCabinet", room.Width / 2 - 1, 0, 90, 4)
end

function Module.meetingRoom(room: Room)
	local z = room.Depth / 2
	local length = math.min(room.Width - 9, 16)
	box(
		room,
		"MeetingTable",
		Vector3.new(0, 3, 1),
		Vector3.new(length, 0.5, 4.4),
		rgb(92, 62, 44),
		Enum.Material.Wood
	)
	for _, side in { -1, 1 } do
		box(
			room,
			"TableLeg",
			Vector3.new(side * length * 0.35, 1.5, 1),
			Vector3.new(0.6, 2.6, 3),
			DARK
		)
		for index = 1, length // 3.4 do
			local x = (index - (length // 3.4 + 1) / 2) * 3.4
			put(room, "Kitchen_DiningChair", x, 1 + side * 3.4, if side == 1 then 0 else 180)
		end
	end
	put(room, "CorkBoard", 0, z - 0.3, 0, 5)
end

function Module.stash(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	lineBack(room, "Metal Shelf", 6, 1.4)
	put(room, "CargoCrate", -x + 2.2, z - 5.4, 6)
	put(room, "CargoCrate", x - 2.2, z - 5.4, -8)
	put(room, "BoxSmall", x - 1.6, -z + 2, 15)
	put(room, "LockerDoor", -x + 0.3, -z + 2.4, 0)
end

-- Homes ----------------------------------------------------------------------

function Module.bedroom(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	-- In a small room the bed goes to one side, to leave a way past it.
	local isLarge = room.Width > 14 and room.Depth > 14
	local bedX = if isLarge then 0 else -x + 4.1
	put(room, "Bed", bedX, z - 4.3, 0)
	put(room, "BedsideTable", bedX + 5.4, z - 1.2, 0)
	if isLarge then
		put(room, "Table_Lamp_Square_On", -5.6, z - 1.6, 0)
		put(room, "Dresser", x - 1.4, -z + 3.2, 90)
	end
end

function Module.childRoom(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	put(room, "BunkBed", -x + 2.8, z - 4.8, 0)
	put(room, "Dresser", x - 2.2, z - 1.4, 0)
	put(room, "Carpet 1", 1, z - 5, 90)
end

function Module.bathroom(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	put(room, "Shower", -x + 2.2, z - 2.2, 0)
	put(room, "Toilet", x - 1.5, z - 2, 0)
	put(room, "BathVanity", x - 1.2, -z + 5, 90)
end

--[[
	A living room with its kitchen along the back wall. seatSide is the wall the
	couch is against.
]]
function Module.livingRoom(room: Room, seatSide: number)
	local x, z = room.Width / 2, room.Depth / 2
	local wall = seatSide * x
	local middle = math.min(-1, z - 11)
	put(room, "Couch_Double", wall - seatSide * 2.4, middle, seatSide * 90)
	put(room, "Furniture_CoffeeTable", wall - seatSide * 6.8, middle, 90)
	put(room, "ArtCoast", wall - seatSide * 0.25, middle, seatSide * 90, 5)
	put(room, "HousePlant", wall - seatSide * 2, middle - 5, 0)
	put(room, "Fridge", wall - seatSide * 2.1, z - 1.8, 0)
	put(room, "Stove", wall - seatSide * 6.4, z - 1.7, 0)
	-- The end stays clear for the door of the room beside it.
	if room.Width > 19 then
		put(room, "KitchenSink", wall - seatSide * 10.8, z - 1.5, 0)
	end
	if room.Width > 21 then
		put(room, "Dresser", wall - seatSide * 15.1, z - 1.2, 0)
		put(room, "CoffeeMachine", wall - seatSide * 15.1, z - 1.2, 0, 4.3)
	end
	if room.Depth > 22 and room.Width > 17 then
		addTable(room, wall - seatSide * 6.5, z - 7.5)
	end
end

-- One room that holds a whole home, with a screened bath in the back corner.
function Module.studio(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	put(room, "Bed", -x + 4.6, z - 5, 0)
	panel(room, Vector3.new(x - 6, 4, z - 3), Vector3.new(0.3, 8, 6), WALL_COLOR)
	put(room, "Shower", x - 2.2, z - 2.2, 0)
	put(room, "Toilet", x - 1.9, z - 6.2, 90)
	if room.Depth > 15 then
		put(room, "Fridge", x - 1.9, -z + 2.2, 90)
		put(room, "Stove", x - 1.8, -z + 6.4, 90)
		put(room, "ArmChair", -x + 2.2, -z + 3, -90)
	end
end

return Module

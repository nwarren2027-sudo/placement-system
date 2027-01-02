--!strict

--[[
	The homes players can own: builds the inside of each kind in ServerStorage, which
	PropertySystem copies for every owner, and marks the doors on the map that lead to
	them. It can also run by itself on a finished map.
]]

const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerStorage = game:GetService("ServerStorage")

const DecorCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PropertySystem/Implementation/DecorCatalog"
)
const PropertyCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PropertySystem/Implementation/PropertyCatalog"
)
const WorldArchitecture = require("./WorldArchitecture")
const WorldInteriors = require("./WorldInteriors")
const WorldPrisonHalls = require("./WorldPrisonHalls")
const WorldProps = require("./WorldProps")
const WorldRooms = require("./WorldRooms")

type Room = WorldRooms.Room
type Plan = { Size: Vector3, DoorX: number, Wall: Color3, Fit: (room: Room) -> () }

local rgb = Color3.fromRGB

-- Thinner than a stud, so that the walls are plaster.
const WALL = 0.9
const TRIM = rgb(246, 244, 238)
const WOOD = rgb(112, 74, 48)
const BRASS = rgb(206, 168, 92)
-- From the floor to the middle of a character.
const STAND_HEIGHT = 3.4
const SIDE_ROOMS = 20

local box = WorldArchitecture.box
local put = WorldRooms.put
local window = WorldPrisonHalls.window

local Module = {}

local function fitSmallHome(room: Room)
	WorldRooms.layFloor(room, "Wood")
	WorldInteriors.layOutHome(room)
	local side = if room.DoorX > 0 then 1 else -1
	WorldRooms.light(room, side * room.Width * 0.22, -2)
	put(room, "Dresser", side * (room.Width / 2 - 1.5), -room.Depth / 2 + 4, side * 90)
end

-- The open middle of a big home: a lounge by the glass, and a kitchen along one side.
local function fitLounge(room: Room, floor: string, glow: Color3)
	local x, z = room.Width / 2, room.Depth / 2
	WorldRooms.layFloor(room, floor)
	WorldRooms.markZone(room, "LivingRoom")
	for _, spot in { -z / 2, z / 2 } do
		WorldRooms.light(room, -x / 2, spot)
		WorldRooms.light(room, x / 2, spot)
	end
	-- A strip of color along the ceiling over the glass, as in the owner's pictures.
	local strip = box(
		room,
		"GlowStrip",
		Vector3.new(0, room.Height - 0.4, z - 0.6),
		Vector3.new(room.Width - 2, 0.3, 0.3),
		glow,
		Enum.Material.Neon
	)
	WorldRooms.decorate(strip)
	put(room, "Rug 2", 0, z - 11, 0)
	put(room, "Furniture_CoffeeTable", 0, z - 11, 0)
	put(room, "Couch_Double", 0, z - 16, 180)
	put(room, "ArmChair", -6.5, z - 11, -90)
	put(room, "ArmChair", 6.5, z - 11, 90)
	put(room, "PottedPlant", -x + 2.5, z - 2.5, 0)
	put(room, "HousePlant", x - 2.5, z - 2.5, 0)
	put(room, "HousePlant", -x + 2.5, -z + 2.5, 0)
end

-- A breakfast bar facing -Z, with stools along its front.
local function addBar(room: Room, x: number, z: number)
	box(room, "Bar", Vector3.new(x, 1.7, z), Vector3.new(13, 3.2, 1.8), WOOD, Enum.Material.Wood)
	box(room, "BarTop", Vector3.new(x, 3.45, z), Vector3.new(13.6, 0.3, 2.6), TRIM)
	for offset = -4.8, 4.8, 4.8 do
		put(room, "Kitchen_BarStool", x + offset, z - 3, 180)
	end
	put(room, "Espresso", x + 4, z, 180, 3.4)
end

local function fitPenthouse(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	WorldRooms.addSideRooms(room, -1, -z, z, SIDE_ROOMS, {
		{ Name = "Study", Share = 12, Fit = WorldRooms.office, Floor = "Wood" },
		{ Name = "Bathroom", Share = 10, Fit = WorldRooms.bathroom },
		{ Name = "Bedroom", Share = 20, Fit = WorldRooms.bedroom, Floor = "Carpet" },
	})
	local rest = WorldRooms.carve(room, -x + SIDE_ROOMS, x, -z, z)
	fitLounge(rest, "Wood", rgb(57, 214, 199))
	local side = rest.Width / 2
	put(rest, "Fridge", side - 2, -2, 90)
	put(rest, "Stove", side - 1.8, -6.4, 90)
	put(rest, "KitchenSink", side - 1.6, -10.8, 90)
	addBar(rest, side - 11, -9)
	WorldRooms.addTable(rest, -side + 8, -4)
	put(rest, "Furniture_Bookshelf_A", -side + 1.4, 7, -90)
	put(rest, "Dresser", side - 1.5, 4, 90)
	put(rest, "ArtBoats", -side + 0.5, 0, -90, 5)
	put(rest, "Jukebox", side - 2, 10, 90)
end

local function fitGym(room: Room)
	local z = room.Depth / 2
	put(room, "BenchPress", -3.5, z - 5, 0)
	put(room, "ExerciseBench", 3.5, z - 5, 0)
	put(room, "Locker", room.Width / 2 - 1.5, 0, 90)
end

local function fitMansion(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	WorldRooms.addSideRooms(room, -1, -z, z, SIDE_ROOMS, {
		{ Name = "Study", Share = 14, Fit = WorldRooms.office, Floor = "Wood" },
		{ Name = "Gym", Share = 16, Fit = fitGym, Floor = "Concrete" },
		{ Name = "Bathroom", Share = 10, Fit = WorldRooms.bathroom },
		{ Name = "Main Bedroom", Share = 20, Fit = WorldRooms.bedroom, Floor = "Carpet" },
	})
	WorldRooms.addSideRooms(room, 1, -z, z, SIDE_ROOMS, {
		{ Name = "Kids' Room", Share = 15, Fit = WorldRooms.childRoom, Floor = "Carpet" },
		{ Name = "Bathroom", Share = 10, Fit = WorldRooms.bathroom },
		{ Name = "Guest Room", Share = 17, Fit = WorldRooms.bedroom, Floor = "Carpet" },
		{ Name = "Kitchen", Share = 18, Fit = WorldRooms.kitchen },
	})
	local hall = WorldRooms.carve(room, -x + SIDE_ROOMS, x - SIDE_ROOMS, -z, z)
	fitLounge(hall, "Marble", rgb(255, 140, 170))
	put(hall, "PoolTable", -11, -12, 90)
	addBar(hall, 11, -10)
	put(hall, "Carpet 1", 0, -2, 90)
	WorldRooms.addTable(hall, -13, 6)
	WorldRooms.addTable(hall, 13, 6)
	put(hall, "Jukebox", hall.Width / 2 - 2, -z + 4, 90)
	put(hall, "Dresser", -hall.Width / 2 + 1.5, -z + 5, -90)
	put(hall, "PottedPlant", -7, -z + 2.5, 0)
	put(hall, "PottedPlant", 7, -z + 2.5, 0)
end

const PLANS = {
	Apartment = {
		Size = Vector3.new(32, 11.4, 25),
		DoorX = 8,
		Wall = rgb(226, 214, 196),
		Fit = fitSmallHome,
	},
	House = {
		Size = Vector3.new(42, 11.4, 38),
		DoorX = 10,
		Wall = rgb(214, 224, 220),
		Fit = fitSmallHome,
	},
	Penthouse = {
		Size = Vector3.new(62, 13, 44),
		DoorX = 10,
		Wall = rgb(232, 230, 226),
		Fit = fitPenthouse,
	},
	Mansion = {
		Size = Vector3.new(84, 13, 62),
		DoorX = 0,
		Wall = rgb(238, 228, 214),
		Fit = fitMansion,
	},
} :: { [string]: Plan }

local function addFrontDoor(room: Room)
	local z = -room.Depth / 2
	local door = box(
		room,
		"FrontDoor",
		Vector3.new(room.DoorX, 4.3, z + 0.2),
		Vector3.new(4.6, 8.2, 0.5),
		WOOD,
		Enum.Material.Wood
	)
	door:SetAttribute("Interaction", "HomeExit")
	for _, trim in
		{
			{ Vector3.new(-2.6, 4.4, 0), Vector3.new(0.6, 8.8, 0.7) },
			{ Vector3.new(2.6, 4.4, 0), Vector3.new(0.6, 8.8, 0.7) },
			{ Vector3.new(0, 8.7, 0), Vector3.new(5.8, 0.6, 0.7) },
		}
	do
		local center = Vector3.new(room.DoorX, 0, z + 0.25) + trim[1]
		WorldRooms.decorate(box(room, "DoorTrim", center, trim[2], TRIM))
	end
	local handle = Vector3.new(room.DoorX + 1.8, 4, z + 0.6)
	WorldRooms.decorate(
		box(room, "DoorHandle", handle, Vector3.new(0.3, 0.9, 0.3), BRASS, Enum.Material.Metal)
	)
end

local function buildShell(room: Room, color: Color3)
	local x, z, height = room.Width / 2, room.Depth / 2, room.Height
	local across = Vector3.new(room.Width + WALL * 2, 1, room.Depth + WALL * 2)
	box(room, "Foundation", Vector3.new(0, -0.5, 0), across, TRIM, Enum.Material.Concrete)
	box(room, "Ceiling", Vector3.new(0, height + 0.5, 0), across, TRIM)
	local isGrand = room.Width > 50
	local front: { WorldPrisonHalls.Opening } = {}
	for _, offset in { -7.5, 7.5 } do
		if math.abs(room.DoorX + offset) < x - 3 then
			table.insert(front, window(room.DoorX + offset, 4.5, 3.4, 8.6))
		end
	end
	local back: { WorldPrisonHalls.Opening } = {}
	if isGrand then
		-- The lounge looks out through one wall of glass.
		local from, to =
			-x + SIDE_ROOMS + 1.5, if room.DoorX == 0 then x - SIDE_ROOMS - 1.5 else x - 1.5
		for pane = 1, 4 do
			local width = (to - from) / 4
			table.insert(back, window(from + (pane - 0.5) * width, width - 0.5, 0.6, height - 1))
		end
	end
	local function wall(from: Vector3, to: Vector3, openings: { WorldPrisonHalls.Opening }?)
		WorldPrisonHalls.wall(room, from, to, height, WALL, color, openings)
	end
	local half = WALL / 2
	wall(Vector3.new(-x - WALL, 0, -z - half), Vector3.new(x + WALL, 0, -z - half), front)
	wall(Vector3.new(-x - WALL, 0, z + half), Vector3.new(x + WALL, 0, z + half), back)
	for _, side in { -1, 1 } do
		local edge = side * (x + half)
		wall(Vector3.new(edge, 0, -z), Vector3.new(edge, 0, z), {
			window(-z * 0.55, 4.5, 5.4, 9.4),
			window(z * 0.5, 4.5, 5.4, 9.4),
		})
	end
end

local function markFurniture(model: Model, kind: string)
	local item = DecorCatalog.Items[kind] :: DecorCatalog.Item
	model:SetAttribute("Furniture", kind)
	model:SetAttribute("Mount", item.Mount)
	if kind == "Dresser" then
		model:SetAttribute("Interaction", "Storage")
	end
end

-- The furniture that players can put in their homes, where both sides can copy it.
local function buildFurniture()
	local old = ReplicatedStorage:FindFirstChild("Furniture")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Furniture"
	for kind, item in DecorCatalog.Items :: { [string]: DecorCatalog.Item } do
		local model = WorldProps.place(item.Model, CFrame.identity, folder)
		model.Name = kind
		markFurniture(model, kind)
	end
	folder.Parent = ReplicatedStorage
end

-- Marks what players can change, for PropertySystem.
local function markParts(model: Model)
	local kinds = {} :: { [string]: string? }
	for kind, item in DecorCatalog.Items :: { [string]: DecorCatalog.Item } do
		kinds[item.Model] = kind
	end
	local floors, zones = {}, {} :: { BasePart }
	for _, item in model:GetChildren() do
		local kind = kinds[item.Name]
		if item:IsA("Model") and kind then
			markFurniture(item, kind)
		elseif item.Name == "Wall" then
			item:SetAttribute("Surface", "Wall")
		elseif item.Name == "PanelLamp" or item.Name == "GlowStrip" then
			item:SetAttribute("Surface", "Light")
		elseif item.Name == "ZoneFloor" and item:IsA("BasePart") then
			item:SetAttribute("Surface", "Floor")
			table.insert(floors, item)
		elseif item.Name == "RoomZone" and item:IsA("BasePart") then
			table.insert(zones, item)
		end
	end
	for index, zone in zones do
		local best, bestArea = nil :: BasePart?, math.huge
		for _, floor in floors do
			local offset = floor.CFrame:PointToObjectSpace(zone.Position)
			local area = floor.Size.X * floor.Size.Z
			local isOver = math.abs(offset.X) < floor.Size.X / 2
				and math.abs(offset.Z) < floor.Size.Z / 2
			if isOver and area < bestArea then
				best, bestArea = floor, area
			end
		end
		if best then
			local name = `{zone:GetAttribute("Room")}{index}`
			zone:SetAttribute("Floor", name)
			best:SetAttribute("Floor", name)
			if bestArea > zone.Size.X * zone.Size.Z * 1.1 then
				-- It runs on under the other rooms, whose floors would flicker with it.
				best.Position -= Vector3.yAxis * 0.02
			end
		end
	end
end

-- Builds the furniture and the inside of every kind of home, in place of the last ones.
function Module.build()
	buildFurniture()
	local old = ServerStorage:FindFirstChild("HomeInteriors")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "HomeInteriors"
	for kind, plan in PLANS do
		local model = Instance.new("Model")
		model.Name = kind
		local room: Room = {
			Frame = CFrame.identity,
			Width = plan.Size.X,
			Height = plan.Size.Y,
			Depth = plan.Size.Z,
			DoorX = plan.DoorX,
			Model = model,
			Base = 0,
			Gap = 0,
			Walk = 0,
			WalkDrop = 0,
		}
		buildShell(room, plan.Wall)
		addFrontDoor(room)
		plan.Fit(room)
		model.WorldPivot = CFrame.identity
		local entrance = Vector3.new(plan.DoorX, STAND_HEIGHT, -plan.Size.Z / 2 + 4)
		model:SetAttribute("Entrance", CFrame.lookAlong(entrance, Vector3.zAxis))
		for _, item in model:GetDescendants() do
			if item.Name == "PanelLamp" then
				-- The lamps shine straight down, which leaves the walls of a home gray.
				local glow = Instance.new("PointLight")
				glow.Color = rgb(255, 226, 190)
				glow.Range = 24
				glow.Brightness = 0.2
				glow.Parent = item;
				(item:FindFirstChildOfClass("SurfaceLight") :: SurfaceLight).Brightness = 0.4
			end
		end
		markParts(model)
		model.Parent = folder
	end
	folder.Parent = ServerStorage
end

local function findDoor(building: Model): BasePart?
	for _, part in building:GetDescendants() do
		if part:IsA("BasePart") and part.Name == "Door" then
			return part
		end
	end
	return nil
end

-- The middle of the way into a building with no door of its own to use, facing out.
local function getEntrance(building: Model): CFrame?
	local frame, size = building:GetAttribute("RoomFrame"), building:GetAttribute("RoomSize")
	local doorX = building:GetAttribute("RoomDoorX")
	if typeof(frame) == "CFrame" and typeof(size) == "Vector3" then
		return frame * CFrame.new(if typeof(doorX) == "number" then doorX else 0, 0, -size.Z / 2)
	end
	local door = findDoor(building)
	if not door then
		return nil
	end
	local out = (door.Position - building:GetBoundingBox().Position) * Vector3.new(1, 0, 1)
	local facing = if door.Size.X > door.Size.Z
		then door.CFrame.LookVector
		else door.CFrame.RightVector
	return CFrame.lookAlong(door.Position, if facing:Dot(out) > 0 then facing else -facing)
end

-- Somewhere flat and empty to stand a sign by the way in, facing away from the building.
function Module.findSignSpot(building: Model): CFrame?
	local entrance = getEntrance(building)
	if not entrance then
		return nil
	end
	local params = RaycastParams.new()
	params.IgnoreWater = true
	for _, out in { 4, 6, 8, 10, 13 } do
		for _, side in { 6, -6, 9, -9, 12, -12 } do
			local from = entrance * Vector3.new(side, 3, -out)
			local hit = workspace:Raycast(from, Vector3.yAxis * -14, params)
			if not hit or hit.Normal.Y < 0.95 then
				continue
			end
			local frame = CFrame.lookAlong(hit.Position, entrance.LookVector)
			local room = frame * CFrame.new(0, 3.6, 0)
			if #workspace:GetPartBoundsInBox(room, Vector3.new(3.4, 6, 3.4)) == 0 then
				return frame
			end
		end
	end
	return nil
end

--[[
	Marks the way into each property. placeSign stands a sign where there is no front
	door to knock on. Returns the properties it found no way into.
]]
function Module.mark(
	root: Instance,
	placeSign: (name: string, frame: CFrame, building: Model) -> Instance
): { string }
	local byBuilding = {} :: { [string]: string? }
	for id, property in PropertyCatalog.Properties :: { [string]: PropertyCatalog.Property } do
		byBuilding[property.BuildingId] = id
	end
	local missing = {}
	for _, building in root:GetDescendants() do
		local buildingId = building:GetAttribute("BuildingId")
		local id = if typeof(buildingId) == "string" then byBuilding[buildingId] else nil
		if not id or not building:IsA("Model") then
			continue
		end
		local old = building:FindFirstChild("HomeKiosk")
		if old then
			old:Destroy()
		end
		local way = nil :: Instance?
		if building:GetAttribute("HouseStyle") then
			way = findDoor(building)
		else
			local spot = Module.findSignSpot(building)
			way = spot and placeSign("HomeKiosk", spot, building)
		end
		if way then
			way:SetAttribute("Property", id)
			way:SetAttribute("ObjectText", (PropertyCatalog.Properties[id] :: any).Name)
		else
			table.insert(missing, id)
		end
	end
	return missing
end

return Module

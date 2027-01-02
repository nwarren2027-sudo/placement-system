--!strict

--[[
	The buildings gangs can own. Any number of gangs can own the same one: its door leads
	each to a private copy of the ground floor.
]]

const CollectionService = game:GetService("CollectionService")

const GangCatalog = require("./GangCatalog")
const GangRules = require("../SystemPackage/GangRules")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PrivateRooms = require("@game/ServerScriptService/Modules/Utilities/PrivateRooms")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")
const moveCharacterAsync = require("@game/ServerScriptService/Modules/Utilities/moveCharacterAsync")

const ID_ATTRIBUTE = "Headquarters"
const DOOR_DISTANCE, STASH_DISTANCE = 20, 14
-- The openings MapTools leaves in these buildings' front walls.
const DOORWAY, GARAGE_DOORWAY = 4.7, 11.5
const DOOR_HEIGHT, SHUTTER_HEIGHT = 8.8, 11.2
const SLAT_GAP = 1.4
const STASH_DOORWAY = Vector3.new(6, 8.7, 0.4)
-- From the floor to the middle of a character.
const STAND_HEIGHT = 3.4
const OPEN_SECONDS = 4
const DOOR_COLOR = Color3.fromRGB(58, 40, 32)
const WALL_COLOR = Color3.fromRGB(70, 74, 80)
const SHUTTER_COLOR = Color3.fromRGB(150, 156, 160)

-- How a building is laid out, from the middle of its floor. Its front is at -Z.
type Layout = { Frame: CFrame, Size: Vector3, DoorX: number, GarageX: number }

local Module = {}

local buildings = {} :: { [string]: Model? }
local rooms: PrivateRooms.PrivateRooms

local function getLayout(building: Model): Layout
	return {
		Frame = building:GetAttribute("RoomFrame") :: CFrame,
		Size = building:GetAttribute("RoomSize") :: Vector3,
		DoorX = building:GetAttribute("RoomDoorX") :: number,
		GarageX = building:GetAttribute("RoomGarageX") :: number,
	}
end

local function addPart(
	parent: Instance,
	name: string,
	frame: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	return Panel.create("Part", {
		Name = name,
		Anchored = true,
		CFrame = frame,
		Size = size,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		TopSurface = Enum.SurfaceType.Smooth,
		BottomSurface = Enum.SurfaceType.Smooth,
	}, parent)
end

local function setInteraction(part: BasePart, kind: string?, text: string?)
	part:SetAttribute("Interaction", kind)
	part:SetAttribute("ObjectText", text)
	if kind then
		CollectionService:AddTag(part, "Interactable")
	else
		CollectionService:RemoveTag(part, "Interactable")
	end
end

-- The map leaves both ways in open.
local function closeFront(building: Model, name: string)
	local layout = getLayout(building)
	local z = -layout.Size.Z / 2 - 0.3
	local function fill(x: number, width: number, height: number)
		local rest = layout.Size.Y - height
		addPart(
			building,
			"DoorTop",
			layout.Frame * CFrame.new(x, height + rest / 2, z),
			Vector3.new(width, rest, 0.5),
			WALL_COLOR
		)
	end
	local door = addPart(
		building,
		"GangDoor",
		layout.Frame * CFrame.new(layout.DoorX, DOOR_HEIGHT / 2, z),
		Vector3.new(DOORWAY, DOOR_HEIGHT, 0.5),
		DOOR_COLOR,
		Enum.Material.Wood
	)
	local handle = addPart(
		building,
		"DoorHandle",
		layout.Frame * CFrame.new(layout.DoorX + 1.7, 4, z),
		Vector3.new(0.3, 1, 1.1),
		Panel.MoneyColor,
		Enum.Material.Metal
	)
	handle.CanCollide = false
	setInteraction(door, "GangDoor", name)
	fill(layout.DoorX, DOORWAY, DOOR_HEIGHT)
	local shutter = addPart(
		building,
		"GangShutter",
		layout.Frame * CFrame.new(layout.GarageX, SHUTTER_HEIGHT / 2, z),
		Vector3.new(GARAGE_DOORWAY, SHUTTER_HEIGHT, 0.5),
		SHUTTER_COLOR,
		Enum.Material.Metal
	)
	for height = SLAT_GAP, SHUTTER_HEIGHT - SLAT_GAP, SLAT_GAP do
		local slat = addPart(
			building,
			"ShutterSlat",
			layout.Frame * CFrame.new(layout.GarageX, height, z - 0.25),
			Vector3.new(GARAGE_DOORWAY, 0.15, 0.15),
			WALL_COLOR,
			Enum.Material.Metal
		)
		slat.CanCollide = false
		slat.CastShadow = false
	end
	shutter:SetAttribute("CarSpot", layout.Frame * CFrame.new(layout.GarageX, 0.1, z - 13))
	setInteraction(shutter, "GangGarage", name)
	fill(layout.GarageX, GARAGE_DOORWAY, SHUTTER_HEIGHT)
end

-- Keeps the ground floor and what is in it, and puts a ceiling on.
local function trim(copy: Model)
	local layout = getLayout(copy)
	local reach = layout.Size / 2 + Vector3.one * 2.5
	for _, item in copy:GetChildren() do
		if item.Name == "UpperFloors" and item:IsA("BasePart") then
			item.Size = Vector3.new(item.Size.X, 1, item.Size.Z)
			item.CFrame = layout.Frame * CFrame.new(0, layout.Size.Y + 0.5, 0)
			continue
		elseif item.Name == "Foundation" or not item:IsA("PVInstance") then
			continue
		end
		local center = if item:IsA("Model")
			then item:GetBoundingBox()
			else (item :: BasePart).CFrame
		local offset = layout.Frame:PointToObjectSpace(center.Position)
		if
			offset.Y > layout.Size.Y + 0.5
			or math.abs(offset.X) > reach.X
			or math.abs(offset.Z) > reach.Z
		then
			item:Destroy()
		end
	end
end

local function findZone(copy: Model, room: string): BasePart?
	for _, item in copy:GetChildren() do
		if item:IsA("BasePart") and item:GetAttribute("Room") == room then
			return item
		end
	end
	return nil
end

local function addStash(copy: Model)
	local zone = findZone(copy, "Stash")
	if not zone then
		warn(`[Gang] {copy.Name} has no stash room.`)
		return
	end
	local depth = zone.Size.Z
	local floor = zone.CFrame * CFrame.new(0, -zone.Size.Y / 2, 0)
	local shelf = addPart(
		copy,
		"GangStash",
		floor * CFrame.new(0, 4, depth / 2 - 2.5),
		Vector3.new(8, 6, 2),
		DOOR_COLOR
	)
	shelf.Transparency = 1
	shelf.CanCollide = false
	setInteraction(shelf, "GangStash", "Gang stash")
	local door = addPart(
		copy,
		"StashDoor",
		floor * CFrame.new(0, STASH_DOORWAY.Y / 2, -depth / 2 - 0.3),
		STASH_DOORWAY,
		SHUTTER_COLOR,
		Enum.Material.DiamondPlate
	)
	setInteraction(door, "GangStashDoor", "Stash room")
end

-- Everything in the copy that depends on the gang.
local function dress(copy: Model, gang: GangRules.Gang)
	local old = copy:FindFirstChild("GangBoard")
	if old then
		old:Destroy()
	end
	local zone = findZone(copy, "Hangout")
	if zone then
		-- Between the doors of the meeting room and the office.
		local board = addPart(
			copy,
			"GangBoard",
			zone.CFrame * CFrame.new(4, -0.4, zone.Size.Z / 2 - 0.2),
			Vector3.new(11, 6, 0.3),
			GangCatalog.getColor(gang.Color):Lerp(Color3.new(), 0.6)
		)
		local face = Panel.create("SurfaceGui", {
			Face = Enum.NormalId.Front,
			SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
			PixelsPerStud = 40,
			LightInfluence = 0,
		}, board)
		Panel.createLabel({
			Text = gang.Emblem,
			Size = UDim2.fromScale(1, 0.62),
			TextSize = 110,
		}, face)
		Panel.createLabel({
			Text = gang.Name,
			Position = UDim2.fromScale(0.04, 0.62),
			Size = UDim2.fromScale(0.92, 0.3),
			TextScaled = true,
			TextColor3 = GangCatalog.getColor(gang.Color),
			Font = Panel.BoldFont,
		}, face)
	end
	local car = copy:FindFirstChild("MuscleCar")
	if car and GangRules.getLevel(gang, "Garage") == 0 then
		car:Destroy()
	end
end

local function create(gang: GangRules.Gang, id: string): PrivateRooms.Place?
	local building = buildings[id]
	if not building then
		return nil
	end
	local layout = getLayout(building)
	local copy = building:Clone()
	trim(copy)
	copy.PrimaryPart = nil
	copy.WorldPivot = layout.Frame
	for _, item in copy:GetChildren() do
		if item:IsA("BasePart") and item.Name == "GangDoor" then
			setInteraction(item, "GangExit", "Front door")
		elseif item:IsA("BasePart") and item.Name == "GangShutter" then
			setInteraction(item, nil)
		end
	end
	addStash(copy)
	dress(copy, gang)
	local frame = PrivateRooms.findFrame(copy, layout.Frame.Position)
	copy.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	copy:PivotTo(frame)
	copy.Parent = workspace
	local entrance = Vector3.new(layout.DoorX, STAND_HEIGHT, -layout.Size.Z / 2 + 4)
	return {
		Owner = gang.Id,
		Id = id,
		Model = copy,
		Entrance = frame * CFrame.lookAlong(entrance, Vector3.zAxis),
	}
end

-- The building a part of it belongs to.
function Module.getId(part: Instance): string?
	local id = part.Parent and part.Parent:GetAttribute(ID_ATTRIBUTE)
	return if typeof(id) == "string" then id else nil
end

function Module.isAtDoor(player: Player, id: string): boolean
	local building = buildings[id]
	local door = building and building:FindFirstChild("GangDoor")
	return door ~= nil and Reach.isNear(player, (door :: BasePart).Position, DOOR_DISTANCE)
end

function Module.isInside(player: Player, gang: GangRules.Gang): boolean
	local place = rooms:GetPlace(player)
	return place ~= nil and place.Owner == gang.Id
end

function Module.isAtStash(player: Player): boolean
	local place = rooms:GetPlace(player)
	local stash = place and place.Model:FindFirstChild("GangStash")
	return stash ~= nil and Reach.isNear(player, (stash :: BasePart).Position, STASH_DISTANCE)
end
Module.StashDistance = STASH_DISTANCE

-- Takes a member from the door into their gang's headquarters.
function Module.enter(player: Player, gang: GangRules.Gang)
	local id = gang.Headquarters
	if not id or rooms:IsBusy(player) then
		return
	end
	local place = rooms:Find(gang.Id, id) or create(gang, id)
	if place then
		rooms:Enter(player, place)
	end
end

function Module.leave(player: Player)
	rooms:Leave(player)
end

-- Opens the door to the stash room for a moment.
function Module.open(door: BasePart)
	door.CanCollide = false
	door.Transparency = 0.8
	task.delay(OPEN_SECONDS, function()
		door.CanCollide = true
		door.Transparency = 0
	end)
end

-- Call it when the player's gang changes. Returns whether they had to leave.
function Module.update(player: Player, gang: GangRules.Gang?): boolean
	local place = rooms:GetPlace(player)
	if not place then
		return false
	elseif gang and gang.Id == place.Owner and gang.Headquarters == place.Id then
		dress(place.Model, gang)
		return false
	end
	rooms:Leave(player)
	return true
end

function Module.forget(player: Player)
	rooms:Forget(player)
end

function Module.release(player: Player)
	rooms:Release(player)
end

function Module.start()
	rooms = PrivateRooms.new({
		MoveAsync = moveCharacterAsync,
		RemoveModel = function(model)
			model:Destroy()
		end,
		OnStayChanged = function() end,
	})
	local ids = {} :: { [string]: string? }
	for _, entry in GangCatalog.Headquarters do
		ids[entry.Name] = entry.Id
	end
	for _, building in workspace:GetDescendants() do
		local id = ids[building.Name]
		if id and building:IsA("Model") and building:GetAttribute("IsHeadquarters") then
			building:SetAttribute(ID_ATTRIBUTE, id)
			buildings[id] = building
			closeFront(building, building.Name)
		end
	end
end

return Module

--!strict

--[[
	Finishes the city's most important interiors: takes the starter fittings out of a
	building's room and divides it into working areas. Runs after every district is
	built, so it changes nothing outside those rooms.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldRooms = require("./WorldRooms")

type Room = WorldRooms.Room
type Layout = (room: Room, name: string) -> ()

local rgb = Color3.fromRGB

const LANE = 5
-- Loose starter fittings. The rest of a room's loose parts are the building itself.
const FITTINGS = {
	Clothes = true,
	Counter = true,
	CounterTop = true,
	RackLeg = true,
	RackRail = true,
	TablePole = true,
	TableTop = true,
	Till = true,
} :: { [string]: boolean? }
const KEPT = {
	DisplayCar = true,
	MuscleCar = true,
	Sedan = true,
	SemiTruck = true,
	Van = true,
} :: { [string]: boolean? }

local put = WorldRooms.put
local lineSide = WorldRooms.lineSide
local addTable = WorldRooms.addTable
local addCounter = WorldRooms.addCounter
local addDesk = WorldRooms.addDesk
local carve = WorldRooms.carve
local box = WorldArchitecture.box

local Module = {}

local function readRoom(model: Model): Room?
	local frame = model:GetAttribute("RoomFrame")
	local size = model:GetAttribute("RoomSize")
	if typeof(frame) ~= "CFrame" or typeof(size) ~= "Vector3" then
		return nil
	end
	local doorX = model:GetAttribute("RoomDoorX")
	return {
		Frame = frame,
		Width = size.X,
		Height = size.Y,
		Depth = size.Z,
		DoorX = if typeof(doorX) == "number" then doorX else 0,
		Model = model,
		Base = 0,
		Gap = 0,
		Walk = 0,
		WalkDrop = 0,
	}
end

local function clear(room: Room)
	for _, item in room.Model:GetChildren() do
		local isProp = item:IsA("Model") and not KEPT[item.Name]
		if not isProp and not FITTINGS[item.Name] then
			continue
		end
		local spot = room.Frame:PointToObjectSpace((item :: PVInstance):GetPivot().Position)
		if
			math.abs(spot.X) < room.Width / 2 + 0.5
			and math.abs(spot.Z) < room.Depth / 2 + 0.5
			and spot.Y > -1
			and spot.Y < room.Height
		then
			item:Destroy()
		end
	end
end

--[[
	Opens the public part of a building in front of its back rooms: floor, zone
	marker, and lamps.
]]
local function openFront(room: Room, depth: number, zone: string, floor: string): Room
	local front =
		carve(room, -room.Width / 2, room.Width / 2, -room.Depth / 2, room.Depth / 2 - depth)
	WorldRooms.layFloor(front, floor)
	WorldRooms.markZone(front, zone)
	for _, x in { -0.25, 0.25 } do
		WorldRooms.light(front, x * front.Width, 0)
	end
	return front
end

local function isClearOfDoor(room: Room, x: number, reach: number): boolean
	return math.abs(x - room.DoorX) > LANE + reach
end

local function layOutBank(room: Room)
	const BACK = 18
	WorldRooms.addBackRooms(room, -room.Width / 2, room.Width / 2, BACK, {
		{
			Name = "Vault",
			Share = 1.25,
			Fit = WorldRooms.vault,
			Floor = "Concrete",
			Front = "Vault",
		},
		{
			Name = "Tellers",
			Share = 1.5,
			Floor = "Marble",
			Front = "Open",
			Fit = function(own)
				-- The staff gate is the gap at the right end of the counter.
				local sections = (own.Width - 6) // 4.8
				local middle = -own.Width / 2 + sections * 2.4 + 0.4
				local z = -own.Depth / 2 + 1
				for index = 1, sections do
					local x = middle + (index - (sections + 1) / 2) * 4.8
					put(own, "ShopCounter", x, z, 0)
					if index % 2 == 1 then
						put(own, "Computer", x, z, 0, 3.2)
						put(own, "Kitchen_BarStool", x, z + 3, 0)
					end
				end
				local glass = WorldRooms.panel(
					own,
					Vector3.new(middle, 6.4, z - 0.5),
					Vector3.new(sections * 4.8, 3, 0.2),
					rgb(168, 196, 204)
				)
				glass.Material = Enum.Material.Glass
				glass.Transparency = 0.6
				WorldRooms.lineBack(own, "FilingCabinet", 2.6, 1.5)
			end,
		},
		{ Name = "Manager", Share = 1, Fit = WorldRooms.office, Floor = "Carpet" },
	})
	local lobby = openFront(room, BACK, "BankLobby", "Marble")
	local x, z = lobby.Width / 2, lobby.Depth / 2
	for _, side in { -1, 1 } do
		put(lobby, "ATM", side * (x - 1.2), -z + 8, side * 90)
		put(lobby, "ATM", side * (x - 1.2), -z + 13, side * 90)
		put(lobby, "PottedPlant", side * 9.5, -z + 2.6, 0)
		put(lobby, "WoodBench", side * 15, -z + 2.4, 180)
		for _, spot in { 0.45, 0.78 } do
			addDesk(lobby, side * x * spot, z - 9, 0)
			put(lobby, "Kitchen_DiningChair", side * x * spot, z - 13.4, 180)
			put(lobby, "ArtBoats", side * (x - 0.25), z * spot, side * 90, 7)
		end
	end
	put(lobby, "Rug 2", 0, 0, 90)
end

local function layOutConvenience(room: Room)
	local isSmall = room.Depth < 28
	local depth = if isSmall then 0 else 12
	local x = room.Width / 2
	if isSmall then
		WorldRooms.addBackRooms(room, -x, -x + 9, 8, {
			{ Name = "Restroom", Share = 1, Fit = WorldRooms.restroom },
		})
	else
		WorldRooms.addBackRooms(room, -x, x, depth, {
			{ Name = "Stockroom", Share = 1.5, Fit = WorldRooms.storage, Floor = "Concrete" },
			{ Name = "Restroom", Share = 1, Fit = WorldRooms.restroom },
			{ Name = "Office", Share = 1.1, Fit = WorldRooms.office, Floor = "Carpet" },
		})
	end
	local shop = openFront(room, depth, "ShopFloor", "Tile")
	local z = shop.Depth / 2
	local counterX = x - 9
	addCounter(shop, counterX, -z + 7, 2)
	put(shop, "CoffeeMachine", counterX + 4, -z + 7, 0, 3.2)
	put(shop, "ShopShelfB", counterX, -z + 1, 0)
	put(shop, "ATM", -x + 1.2, -z + 3.5, -90)
	local from = if isSmall then z - 5 else z - 6
	-- A small shop has its restroom in the corner the first aisle would reach.
	for aisle = if isSmall then -x + 16 else -x + 7, x - 12, 9 do
		if isClearOfDoor(shop, aisle, 1) then
			for spot = -z + 12, from - 2, 4.8 do
				put(shop, "ShopShelfA", aisle - 1.4, spot, 90)
				put(shop, "ShopShelfA", aisle + 1.4, spot, -90)
			end
		end
	end
	if isSmall then
		put(shop, "DrinksFridge", x - 3.2, z - 2.8, 0)
		put(shop, "PastryCase", 8, z - 2, 0)
		put(shop, "ShopShelfA", 14, z - 1.6, 0)
		put(shop, "ShopShelfA", -8, z - 1.6, 0)
	else
		lineSide(shop, 1, "DrinksFridge", 7, 2.7, z - 23, z - 1)
	end
end

-- A velvet tray with gold on it, for the top of a glass case.
local function addJewels(room: Room, x: number, z: number)
	const HEIGHT = 2.9
	local tray = box(
		room,
		"JewelTray",
		Vector3.new(x, HEIGHT, z),
		Vector3.new(2, 0.12, 1.4),
		rgb(36, 28, 62),
		Enum.Material.Fabric
	)
	WorldRooms.decorate(tray)
	for index, color in { rgb(236, 190, 84), rgb(214, 232, 244), rgb(236, 190, 84) } do
		local jewel = box(
			room,
			"Jewel",
			Vector3.new(x + (index - 2) * 0.6, HEIGHT + 0.14, z),
			Vector3.new(0.34, 0.16, 0.34),
			color,
			if index == 2 then Enum.Material.Glass else Enum.Material.Metal
		)
		jewel.Reflectance = 0.3
		WorldRooms.decorate(jewel)
	end
end

local function layOutJewelry(room: Room)
	const BACK = 12
	local x = room.Width / 2
	WorldRooms.addBackRooms(room, -x, x, BACK, {
		{ Name = "Workshop", Share = 1, Fit = WorldRooms.workshop, Floor = "Wood" },
		{
			Name = "Strongroom",
			Share = 1.1,
			Fit = WorldRooms.storage,
			Floor = "Concrete",
			Front = "Bars",
		},
		{ Name = "Office", Share = 1, Fit = WorldRooms.office, Floor = "Carpet" },
	})
	local shop = openFront(room, BACK, "Showroom", "Carpet")
	local z = shop.Depth / 2
	for _, side in { -1, 1 } do
		lineSide(shop, side, "Display_Case_Wide", 7.4, 1.8, -z + 5, z - 4)
		for index = 0, 2 do
			put(shop, "Display_Case_Half", side * (8 + index * 3), -2, 0)
			put(shop, "Display_Case_Half", side * (8 + index * 3), 0.9, 180)
			addJewels(shop, side * (8 + index * 3), -2)
			addJewels(shop, side * (8 + index * 3), 0.9)
		end
		put(shop, "PottedPlant", side * 8.5, -z + 2.4, 0)
	end
	addCounter(shop, 0, z - 7, 2)
end

local function layOutClothing(room: Room)
	const BACK = 12
	local x = room.Width / 2
	WorldRooms.addBackRooms(room, -x, x, BACK, {
		{ Name = "Fitting Rooms", Share = 1.5, Fit = WorldRooms.fittingRooms, Floor = "Carpet" },
		{ Name = "Stockroom", Share = 1.3, Fit = WorldRooms.storage, Floor = "Concrete" },
		{ Name = "Restroom", Share = 1, Fit = WorldRooms.restroom },
	})
	local shop = openFront(room, BACK, "ShopFloor", "Wood")
	local z = shop.Depth / 2
	for _, side in { -1, 1 } do
		put(shop, "Mannequin", side * 9, -z + 3, 0)
		put(shop, "Mannequin", side * (x - 6), -z + 3, 0)
		lineSide(shop, side, "ShopShelfB", 5, 0.7, -z + 8, z - 5)
		for rackX = 11, x - 6, 11 do
			for rackZ = -z + 9, z - 13, 8 do
				put(shop, "ClothesRack", side * rackX, rackZ, 0)
			end
		end
	end
	addCounter(shop, x * 0.5, z - 6, 2)
end

local function layOutRestaurant(room: Room)
	local backDepth = math.min(15, room.Depth * 0.45)
	local x = room.Width / 2
	WorldRooms.addBackRooms(room, -x, x, backDepth, {
		{ Name = "Restroom", Share = 0.9, Fit = WorldRooms.restroom },
		{ Name = "Kitchen", Share = 2.2, Fit = WorldRooms.kitchen, Front = "Hatch" },
		{ Name = "Cold Store", Share = 0.8, Fit = WorldRooms.storage, Floor = "Concrete" },
	})
	local dining = openFront(room, backDepth, "DiningRoom", "Wood")
	local z = dining.Depth / 2
	for _, side in { -1, 1 } do
		lineSide(dining, side, "DinerBooth", 8, 3, -z + 2, z - 6)
		for tableX = 9.5, x - 12, 10 do
			for tableZ = math.min(-z + 8, 0), math.max(z - 8, 0), 8 do
				addTable(dining, side * tableX, tableZ)
			end
		end
	end
	put(dining, "ShopCounter", 6, -z + 3, 180)
	put(dining, "CashRegister", 6, -z + 3, 180, 3.2)
	put(dining, "PottedPlant", -6.6, -z + 2.4, 0)
end

-- The cars and their turntables stay where they are, in the middle of the hall.
local function layOutDealership(room: Room)
	local hall = openFront(room, 0, "Showroom", "Marble")
	local x, z = hall.Width / 2, hall.Depth / 2
	addCounter(hall, 0, z - 3.6, 2)
	put(hall, "Study_OfficeChair", 0, z - 1.4, 0)
	for _, side in { -1, 1 } do
		put(hall, "ArtCoast", side * x * 0.5, z - 0.3, 0, 6)
		put(hall, "FilingCabinet", side * 7.4, z - 1.4, 0)
		put(hall, "PottedPlant", side * (x - 2), z - 2, 0)
	end
end

local function addReception(front: Room, z: number)
	local x = front.Width / 2
	for index = -1, 1 do
		put(front, "ShopCounter", index * 4.8, z, 0)
	end
	put(front, "Computer", -4.8, z, 0, 3.2)
	put(front, "Study_OfficeChair", -3, z + 3, 0)
	put(front, "Study_OfficeChair", 3, z + 3, 0)
	for _, side in { -1, 1 } do
		lineSide(front, side, "WoodBench", 7.6, 1.6, -front.Depth / 2 + 4, front.Depth / 2 - 3)
		put(front, "WoodBench", side * x * 0.55, -front.Depth / 2 + 5, 180)
		put(front, "PottedPlant", side * 10, -front.Depth / 2 + 2.6, 0)
	end
end

--[[
	A public front, then rooms on both sides of a hall with more across its end.
	Returns the front and the hall.
]]
local function layOutWings(
	room: Room,
	names: { Front: string, Hall: string },
	depths: { Front: number, Back: number, Side: number },
	rooms: {
		Left: { WorldRooms.RoomSpec },
		Right: { WorldRooms.RoomSpec },
		Back: { WorldRooms.RoomSpec },
	}
): (Room, Room)
	local x, z = room.Width / 2, room.Depth / 2
	local sideFrom, sideTo = -z + depths.Front, z - depths.Back
	WorldRooms.addBackRooms(room, -x, x, depths.Back, rooms.Back, x - depths.Side - 4)
	WorldRooms.addSideRooms(room, -1, sideFrom, sideTo, depths.Side, rooms.Left)
	WorldRooms.addSideRooms(room, 1, sideFrom, sideTo, depths.Side, rooms.Right)
	local front = openFront(room, room.Depth - depths.Front, names.Front, "Marble")
	local hall = carve(room, -x + depths.Side, x - depths.Side, sideFrom, sideTo)
	WorldRooms.layFloor(hall, "Tile")
	WorldRooms.markZone(hall, names.Hall)
	for spot = sideFrom + 8, sideTo - 4, 16 do
		WorldRooms.light(room, 0, spot)
	end
	return front, hall
end

local function layOutPolice(room: Room)
	local lobby, bullpen = layOutWings(
		room,
		{ Front = "PoliceLobby", Hall = "Bullpen" },
		{ Front = 30, Back = 24, Side = 18 },
		{
			Left = {
				{ Name = "Interview 1", Share = 1, Fit = WorldRooms.interview, Floor = "Carpet" },
				{ Name = "Interview 2", Share = 1, Fit = WorldRooms.interview, Floor = "Carpet" },
				{ Name = "Evidence", Share = 1.4, Fit = WorldRooms.evidence, Floor = "Concrete" },
				{ Name = "Locker Room", Share = 1.4, Fit = WorldRooms.lockerRoom },
				{ Name = "Restroom", Share = 1.1, Fit = WorldRooms.restroom },
			},
			Right = {
				{ Name = "Booking", Share = 1.3, Fit = WorldRooms.office },
				{
					Name = "Cell 1",
					Share = 1,
					Fit = WorldRooms.holdingCell,
					Floor = "Concrete",
					Front = "Bars",
				},
				{
					Name = "Cell 2",
					Share = 1,
					Fit = WorldRooms.holdingCell,
					Floor = "Concrete",
					Front = "Bars",
				},
				{
					Name = "Cell 3",
					Share = 1,
					Fit = WorldRooms.holdingCell,
					Floor = "Concrete",
					Front = "Bars",
				},
				{ Name = "Equipment", Share = 1.3, Fit = WorldRooms.evidence, Floor = "Concrete" },
			},
			Back = {
				{ Name = "Chief", Share = 1.8, Fit = WorldRooms.office, Floor = "Carpet" },
				{ Name = "Briefing", Share = 1.4, Fit = WorldRooms.briefing, Floor = "Carpet" },
				{ Name = "Break Room", Share = 1.8, Fit = WorldRooms.staffRoom },
			},
		}
	)
	addReception(lobby, lobby.Depth / 2 - 5)
	put(lobby, "MetalDetector", 13, lobby.Depth / 2 - 5, 0)
	for z = -bullpen.Depth / 2 + 8, bullpen.Depth / 2 - 8, 12 do
		for _, side in { -1, 1 } do
			addDesk(bullpen, side * 5.5, z, side * -90)
		end
	end
end

local function layOutHospital(room: Room)
	local lobby, hall = layOutWings(
		room,
		{ Front = "HospitalReception", Hall = "HospitalHall" },
		{ Front = 30, Back = 24, Side = math.min(room.Width * 0.38, 30) },
		{
			Left = {
				{ Name = "Exam 1", Share = 1, Fit = WorldRooms.examRoom },
				{ Name = "Exam 2", Share = 1, Fit = WorldRooms.examRoom },
				{ Name = "Ward A", Share = 2, Fit = WorldRooms.ward },
			},
			Right = {
				{ Name = "Pharmacy", Share = 1, Fit = WorldRooms.pharmacy },
				{ Name = "Doctor", Share = 1, Fit = WorldRooms.office, Floor = "Carpet" },
				{ Name = "Restroom", Share = 0.8, Fit = WorldRooms.restroom },
				{ Name = "Ward B", Share = 1.6, Fit = WorldRooms.ward },
			},
			Back = {
				{ Name = "Surgery", Share = 1.2, Fit = WorldRooms.surgery },
				{ Name = "Staff Room", Share = 1, Fit = WorldRooms.staffRoom },
			},
		}
	)
	addReception(lobby, lobby.Depth / 2 - 6)
	put(hall, "MedicalBed", 0, hall.Depth / 2 - 4.6, 0)
end

const HEADQUARTERS: { [string]: (room: Room) -> () } = {
	["Brickyard Social Club"] = function(room)
		put(room, "Rug 2", 0, 0, 0)
		put(room, "Jukebox", room.Width / 2 - 2, 3, 90)
	end,
	["Palmetto Billiards"] = function(room)
		put(room, "PoolTable", -5, 0, 90)
		put(room, "PoolTable", 6, 0, 90)
	end,
	["Courtside Boxing Gym"] = function(room)
		put(room, "BenchPress", -4, 0, 0)
		put(room, "BenchPress", 6, 0, 0)
		put(room, "ExerciseBench", 1, 6, 0)
	end,
	["Tidewater Salvage"] = function(room)
		put(room, "CraftBench", -4, 2, 0)
		put(room, "PackingDesk", 4, 2, 0)
		put(room, "StreetBarrel", 9, 2, 0)
	end,
	["Mercado Ballroom"] = function(room)
		for column = -1, 1 do
			for row = -1, 1 do
				local isLit = (column + row) % 2 == 0
				local tile = box(
					room,
					"DanceTile",
					Vector3.new(column * 6, 0.24, row * 5),
					Vector3.new(6, 0.1, 5),
					if isLit then rgb(190, 96, 196) else rgb(58, 34, 74),
					if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
				)
				WorldRooms.decorate(tile)
			end
		end
	end,
}

local function layOutHeadquarters(room: Room, name: string)
	const BACK = 15
	const BAY = 8
	local x = room.Width / 2
	local garageX = room.Model:GetAttribute("RoomGarageX")
	local bayEdge = if typeof(garageX) == "number" then garageX - BAY else x - BAY * 2
	WorldRooms.addBackRooms(room, -x, x, BACK, {
		{ Name = "Meeting", Share = 1.4, Fit = WorldRooms.meetingRoom, Floor = "Wood" },
		{ Name = "Office", Share = 1, Fit = WorldRooms.office, Floor = "Carpet" },
		{ Name = "Stash", Share = 1, Fit = WorldRooms.stash, Floor = "Concrete" },
	})
	local front = room.Depth / 2 - BACK
	WorldRooms.addDivider(room, bayEdge, -room.Depth / 2, front, front - 6)
	local lounge = carve(room, -x, bayEdge, -room.Depth / 2, front)
	WorldRooms.layFloor(lounge, "Wood")
	WorldRooms.markZone(lounge, "Hangout")
	WorldRooms.light(lounge, 0, 0)
	local bay = carve(room, bayEdge, x, -room.Depth / 2, front)
	WorldRooms.layFloor(bay, "Concrete")
	WorldRooms.markZone(bay, "Garage")
	WorldRooms.light(bay, 0, 0)
	lineSide(bay, 1, "Metal Shelf", 6.4, 1.4, 0, bay.Depth / 2 - 6)
	for _, item in room.Model:GetChildren() do
		if KEPT[item.Name] and item:IsA("Model") then
			-- Leaves room to walk past it on the side with the way through.
			item:PivotTo(item:GetPivot() + room.Frame.RightVector * 2.5)
		end
	end

	local left, back = lounge.Width / 2, lounge.Depth / 2
	for index = 0, 2 do
		put(lounge, "ShopCounter", -left + 4.4, -back + 5 + index * 4.8, 90)
		put(lounge, "Kitchen_BarStool", -left + 7.4, -back + 5 + index * 4.8, 90)
	end
	lineSide(lounge, -1, "ShopShelfB", 4.8, 0.7, -back + 2, -back + 17)
	put(lounge, "Couch_Double", -left + 2.6, back - 8, -90)
	put(lounge, "Furniture_CoffeeTable", -left + 7, back - 8, 90)
	put(lounge, "ArtBoats", -left + 0.3, back - 8, -90, 6)
	local theme = HEADQUARTERS[name]
	if theme then
		theme(carve(lounge, -left + 10, left, -back + 8, back))
	end
end

-- A warehouse keeps its goods. Only the corner for the office is cleared.
local function layOutWarehouse(room: Room)
	const DEPTH = 13
	local x, z = room.Width / 2, room.Depth / 2
	local edge = math.min(-x + 30, x - 16)
	clear(carve(room, -x, edge + 2, z - DEPTH - 6, z))
	clear(carve(room, edge, edge + 12, z - 6, z))
	clear(carve(room, room.DoorX - 6, room.DoorX + 6, -z, z - DEPTH))
	WorldRooms.light(room, room.DoorX, -z + 9)
	WorldRooms.markZone(room, "WarehouseFloor")
	local specs: { WorldRooms.RoomSpec } = {
		{ Name = "Office", Share = 1, Fit = WorldRooms.office, Floor = "Carpet" },
		{ Name = "Break Room", Share = 1.2, Fit = WorldRooms.staffRoom },
	}
	WorldRooms.addBackRooms(room, -x, edge, DEPTH, specs)
	put(room, "PalletRack", edge + 6, z - 2.4, 0)
end

local function layOutApartments(room: Room)
	const LOBBY, HALL, UNIT = 11, 7, 14
	local x, z = room.Width / 2, room.Depth / 2
	local depth = (room.Width - HALL) / 2
	local count = math.max((room.Depth - LOBBY) // UNIT, 1)
	for side, first in { [-1] = 0, [1] = count } do
		local specs: { WorldRooms.RoomSpec } = {}
		for index = 1, count do
			table.insert(specs, {
				Name = `Apartment {first + index}`,
				Share = 1,
				Fit = WorldRooms.studio,
				Floor = "Wood",
			})
		end
		WorldRooms.addSideRooms(room, side, -z + LOBBY, z, depth, specs)
	end
	local lobby = openFront(room, room.Depth - LOBBY, "ApartmentLobby", "Marble")
	WorldRooms.layFloor(carve(room, -HALL / 2, HALL / 2, -z + LOBBY, z), "Carpet")
	for spot = -z + LOBBY + 8, z - 4, 16 do
		WorldRooms.light(room, 0, spot)
	end
	for index = -1, 1 do
		put(lobby, "LockerDoor", -x + 0.3, index * 2.8, 0)
	end
	put(lobby, "WoodBench", x - 1.8, 0, 90)
	put(lobby, "PottedPlant", x - 7, LOBBY / 2 - 2.8, 0)
end

-- Two homes behind two front doors, with the party wall between them.
local function layOutDuplex(room: Room)
	local x, z = room.Width / 2, room.Depth / 2
	for side, name in { [-1] = "Left Home", [1] = "Right Home" } do
		local from, to = math.min(side * 0.6, side * x), math.max(side * 0.6, side * x)
		local home = carve(room, from, to, -z, z)
		WorldRooms.markZone(home, name)
		WorldRooms.studio(home)
	end
end

-- A wing too narrow for rooms along its side: they go across the far end.
local function layOutNarrowHome(room: Room)
	const BACK = 15
	local x = room.Width / 2
	WorldRooms.addBackRooms(room, -x, x, BACK, {
		{ Name = "Bedroom", Share = 1.5, Fit = WorldRooms.bedroom, Floor = "Carpet" },
		{ Name = "Bathroom", Share = 1, Fit = WorldRooms.bathroom },
	})
	local living = carve(room, -x, x, -room.Depth / 2, room.Depth / 2 - BACK)
	local z = living.Depth / 2
	WorldRooms.markZone(living, "LivingRoom")
	put(living, "Fridge", -x + 1.8, z - 9, -90)
	put(living, "Stove", -x + 1.6, z - 13.2, -90)
	put(living, "KitchenSink", -x + 1.5, z - 17.6, -90)
	put(living, "Couch_Double", x - 2.4, 0, 90)
	put(living, "Furniture_CoffeeTable", x - 6.8, 0, 90)
	put(living, "ArtCoast", x - 0.25, 0, 90, 5)
end

function Module.layOutHome(room: Room)
	const BATH, NARROW = 7.9, 26
	if room.Model:GetAttribute("HouseStyle") == "Duplex" then
		layOutDuplex(room)
		return
	elseif room.Width < NARROW then
		layOutNarrowHome(room)
		return
	end
	local bath = if room.Depth < 24 then BATH else 8.6
	local x, z = room.Width / 2, room.Depth / 2
	-- The bedrooms go to the side away from the front door, and stop short of it.
	local side = if room.DoorX > 0 then -1 else 1
	local width = math.clamp(room.Width * 0.4, 12.4, 17)
	width = math.min(width, x + math.abs(room.DoorX) - 3.6)
	local specs: { WorldRooms.RoomSpec } = {
		{
			Name = "Bedroom",
			Share = math.min(room.Depth - bath, 17),
			Fit = WorldRooms.bedroom,
			Floor = "Carpet",
		},
		{ Name = "Bathroom", Share = bath, Fit = WorldRooms.bathroom },
	}
	if room.Depth > 36 then
		table.insert(specs, {
			Name = "Spare Room",
			Share = room.Depth - bath - 17,
			Fit = WorldRooms.childRoom,
			Floor = "Carpet",
		})
	end
	WorldRooms.addSideRooms(room, side, -z, z, width, specs)
	local living = if side < 0
		then carve(room, -x + width, x, -z, z)
		else carve(room, -x, x - width, -z, z)
	WorldRooms.markZone(living, "LivingRoom")
	WorldRooms.livingRoom(living, -side)
end

const LAYOUTS: { [string]: Layout } = {
	Bank = layOutBank,
	BankTower = layOutBank,
	Clothing = layOutClothing,
	Convenience = layOutConvenience,
	Dealership = layOutDealership,
	GasStation = layOutConvenience,
	Headquarters = layOutHeadquarters,
	Hospital = layOutHospital,
	Jewelry = layOutJewelry,
	Market = layOutConvenience,
	Police = layOutPolice,
	Restaurant = layOutRestaurant,
	Warehouse = layOutWarehouse,
}
const KEEPS_FITTINGS = { Warehouse = true } :: { [string]: boolean? }

-- One home of each design in each neighborhood, and one apartment house in each territory.
local function getHome(model: Model, id: string, use: string): (Layout?, string?)
	local style = model:GetAttribute("HouseStyle")
	if style then
		return Module.layOutHome, `{(model.Parent :: Instance).Name}/{style}`
	elseif use == "Apartments" then
		local territory = model:GetAttribute("Territory") or string.sub(id, 1, 3)
		return layOutApartments, `Apartments/{territory}`
	end
	return nil, nil
end

--[[
	Fits out every building that has a layout and a room to put it in. Returns how
	many of each use were finished.
]]
function Module.buildAsync(root: Instance): { [string]: number }
	local finished: { [string]: number } = {}
	local homes: { [string]: boolean? } = {}
	for _, model in root:GetDescendants() do
		local id, use = model:GetAttribute("BuildingId"), model:GetAttribute("BuildingUse")
		if not model:IsA("Model") or typeof(id) ~= "string" or typeof(use) ~= "string" then
			continue
		end
		local room = readRoom(model)
		if not room then
			continue
		end
		local layout: Layout? = LAYOUTS[use]
		if not layout then
			local home, key = getHome(model, id, use)
			if not home or not key or homes[key] then
				continue
			end
			homes[key] = true
			layout = home
		end
		if not KEEPS_FITTINGS[use] then
			clear(room)
		end
		if layout then
			layout(room, model.Name)
			model:SetAttribute("InteriorFinished", true)
			finished[use] = (finished[use] or 0) + 1
			task.wait()
		end
	end
	return finished
end

return Module

--!strict

const CollectionService = game:GetService("CollectionService")

const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const DealerCatalog = require("./DealerCatalog")
const GarageServerService = require("../SystemPackage/GarageServerService")
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const TuningCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/TuningSystem/Implementation/TuningCatalog"
)
const VehicleCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/Implementation/VehicleCatalog"
)
const VehicleServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/SystemPackage/VehicleServerService"
)

-- Room for the longest car, from just above the ground.
const CAR_ROOM = Vector3.new(8.5, 4, 19.5)
-- As WorldRoads.buildParkingLot draws the stalls.
const STALL_WIDTH, STALL_DEPTH, LOT_EDGE = 11, 20, 6
const DRIVEWAY_ROOM = 24
-- In front of a dealership's doors, from the middle of its forecourt toward the street.
const DELIVERY_OFFSET = -2
-- Players walk from a dock's sign, or from the boat dealer's desk, to where a boat appears.
const DOCK_DISTANCE, DEALER_DOCK_DISTANCE = 260, 450
const BERTH_TAG = "BoatSpawn"
-- The sea's surface is at 0.
const SUNK_Y = -2
-- A little stern may stick out, or the largest yacht would fit nowhere.
const OVERHANG = 3

local Module = {}

local function isFree(frame: CFrame): boolean
	local middle = frame * CFrame.new(0, CAR_ROOM.Y / 2 + 0.5, 0)
	return #workspace:GetPartBoundsInBox(middle, CAR_ROOM) == 0
end

-- The closest empty stall, with the car's front toward the middle of the lot.
local function findStall(lot: Instance, near: Vector3): CFrame?
	local surface = lot:FindFirstChild("Surface")
	local driveway = lot:FindFirstChild("Driveway")
	if not surface or not surface:IsA("BasePart") or not driveway then
		return nil
	end
	local size = surface.Size
	local driveSide =
		math.sign(surface.CFrame:PointToObjectSpace((driveway :: BasePart).Position).X)
	local best, bestDistance = nil :: CFrame?, math.huge
	for along = -size.Z / 2 + LOT_EDGE + STALL_WIDTH / 2, size.Z / 2 - LOT_EDGE, STALL_WIDTH do
		for _, side in { -1, 1 } do
			if side == driveSide and math.abs(along) < DRIVEWAY_ROOM then
				continue
			end
			local place = Vector3.new(side * (size.X - STALL_DEPTH) / 2, size.Y / 2, along)
			local position = surface.CFrame:PointToWorldSpace(place)
			local frame = CFrame.lookAlong(position, surface.CFrame.RightVector * -side)
			local distance = (position - near).Magnitude
			if distance < bestDistance and isFree(frame) then
				best, bestDistance = frame, distance
			end
		end
	end
	return best
end

-- The closest empty berth a boat fits in, with its bow toward open water.
local function findBerth(near: Vector3, hull: Vector3, reach: number): CFrame?
	local best, bestDistance = nil :: CFrame?, reach
	for _, berth in CollectionService:GetTagged(BERTH_TAG) do
		local frame = berth:GetPivot()
		local distance = (frame.Position - near).Magnitude
		local hasRoom = (berth:GetAttribute("MaxBeam") :: number) >= hull.X
			and (berth:GetAttribute("MaxLength") :: number) + OVERHANG >= hull.Z
		if not hasRoom or distance >= bestDistance then
			continue
		end
		local middle = frame * CFrame.new(0, hull.Y / 2 + 0.5, 0)
		if #workspace:GetPartBoundsInBox(middle, hull) == 0 then
			best, bestDistance = frame, distance
		end
	end
	return best
end

local function findCarSpot(near: Vector3): CFrame?
	for _, desk in InteractionServerService:GetTargets("Dealer") do
		local building = DealerCatalog.getDealer(desk)
		local forecourt = building and building:FindFirstChild("Forecourt")
		if desk:GetPivot().Position == near and forecourt and forecourt:IsA("BasePart") then
			local frame = forecourt.CFrame * CFrame.new(0, forecourt.Size.Y / 2, DELIVERY_OFFSET)
			return if isFree(frame) then frame else nil
		end
	end
	for _, kiosk in InteractionServerService:GetTargets("Garage") do
		if kiosk:GetPivot().Position == near and kiosk.Parent then
			return findStall(kiosk.Parent, near)
		end
	end
	return nil
end

-- Where to put a car or boat for someone at the desk or kiosk at this position.
local function findSpot(near: Vector3, modelId: string): (CFrame?, string?)
	local hull = VehicleCatalog.Vehicles[modelId].Hull
	if not hull then
		return findCarSpot(near), "There's no free parking space here."
	end
	local isAtDealer = false
	for _, desk in InteractionServerService:GetTargets("Dealer") do
		isAtDealer = isAtDealer or desk:GetPivot().Position == near
	end
	local reach = if isAtDealer then DEALER_DOCK_DISTANCE else DOCK_DISTANCE
	return findBerth(near, hull, reach), "There's no free berth big enough here."
end

local function spawnCar(player: Player, car: GarageServerService.Car, frame: CFrame): Model?
	local look, wheelsFrom = TuningCatalog.getLook(car)
	local model = VehicleServerService:Spawn(car.Model, frame, look, wheelsFrom)
	if not model then
		return nil
	end
	local isBoat = VehicleCatalog.Vehicles[car.Model].Hull ~= nil
	if not isBoat then
		for name, value in TuningCatalog.getTuning(car) :: { [string]: number } do
			model:SetAttribute(name, value)
		end
	end
	model:SetAttribute("Interaction", if isBoat then "OwnedBoat" else "OwnedVehicle")
	model:SetAttribute("ObjectText", `{player.DisplayName}'s {model.Name}`)
	CollectionService:AddTag(model, "Interactable")
	return model
end

function Module:Init()
	GarageServerService:Configure({
		GetOwned = function(player)
			local data = DataServerService:GetData(player)
			return data and data.Vehicles.Owned
		end,
		Purchase = function(player, modelId, price, dealerName, deliver)
			local name = VehicleCatalog.Vehicles[modelId].Name
			local wasBought, problem =
				CurrencyServerService:Purchase(player, price, `{name}, {dealerName}`, deliver)
			if wasBought then
				DataServerService:SaveSoon(player)
			end
			return wasBought, problem
		end,
		GetName = function(modelId)
			return VehicleCatalog.Vehicles[modelId].Name
		end,
		FindSpot = findSpot,
		GetHome = function(modelId)
			return if VehicleCatalog.Vehicles[modelId].Hull then "Dock" else "Garage"
		end,
		Spawn = spawnCar,
		Remove = function(model)
			VehicleServerService:Remove(model)
		end,
		IsLost = function(model)
			return model:GetPivot().Position.Y < SUNK_Y
		end,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
	})
	DataServerService:ObserveLoaded(function(player)
		GarageServerService:Refresh(player)
	end)
	InteractionServerService:Register("Dealer", {
		ActionText = "See what's for sale",
		ObjectText = "Sales desk",
		MaxDistance = 9,
		Use = function(player, target)
			local building = DealerCatalog.getDealer(target)
			local prices = building and DealerCatalog.Dealers[building.Name]
			if building and prices then
				GarageServerService:OpenDealer(
					player,
					{ Name = building.Name, Prices = prices },
					target:GetPivot().Position
				)
			end
			return nil
		end,
	})
	InteractionServerService:Register("Garage", {
		ActionText = "Your cars",
		ObjectText = "Garage",
		MaxDistance = 9,
		Use = function(player, target)
			GarageServerService:OpenGarage(player, "Garage", target:GetPivot().Position)
			return nil
		end,
	})
	InteractionServerService:Register("Dock", {
		ActionText = "Your boats",
		ObjectText = "Boat dock",
		MaxDistance = 9,
		Use = function(player, target)
			GarageServerService:OpenGarage(player, "Dock", target:GetPivot().Position)
			return nil
		end,
	})
	local function enter(player: Player, target: Instance): string?
		local model = target :: Model
		local role = GarageServerService:GetRole(player, model)
		if not role then
			return "It's locked."
		end
		local didEnter = if role == "Driver"
			then VehicleServerService:Enter(player, model)
			else VehicleServerService:EnterAsPassenger(player, model)
		return if didEnter then nil else "There's no free seat."
	end
	InteractionServerService:Register("OwnedVehicle", {
		ActionText = "Get in",
		ObjectText = "Car",
		MaxDistance = 13,
		Use = enter,
	})
	InteractionServerService:Register("OwnedBoat", {
		ActionText = "Board",
		ObjectText = "Boat",
		MaxDistance = VehicleCatalog.BoardDistance,
		Use = enter,
	})
end

return Module

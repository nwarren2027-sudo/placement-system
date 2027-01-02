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
-- The sea's surface is at 0.
const SUNK_Y = -2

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

-- Where to put a car for someone at the desk or kiosk at this position.
local function findSpot(near: Vector3): CFrame?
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

local function spawnCar(player: Player, car: GarageServerService.Car, frame: CFrame): Model?
	local look, wheelsFrom = TuningCatalog.getLook(car)
	local model = VehicleServerService:Spawn(car.Model, frame, look, wheelsFrom)
	if not model then
		return nil
	end
	for name, value in TuningCatalog.getTuning(car) :: { [string]: number } do
		model:SetAttribute(name, value)
	end
	model:SetAttribute("Interaction", "OwnedVehicle")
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
		ActionText = "Buy a car",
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
			GarageServerService:OpenGarage(player, target:GetPivot().Position)
			return nil
		end,
	})
	InteractionServerService:Register("OwnedVehicle", {
		ActionText = "Get in",
		ObjectText = "Car",
		MaxDistance = 13,
		Use = function(player, target)
			local model = target :: Model
			local role = GarageServerService:GetRole(player, model)
			if not role then
				return "It's locked."
			end
			local didEnter = if role == "Driver"
				then VehicleServerService:Enter(player, model)
				else VehicleServerService:EnterAsPassenger(player, model)
			return if didEnter then nil else "There's no free seat."
		end,
	})
end

return Module

--!strict

const CollectionService = game:GetService("CollectionService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")

const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const VehicleCatalog = require("./VehicleCatalog")
const VehicleServerService = require("../SystemPackage/VehicleServerService")

-- shortcut: four cars anyone can take, on the street beside the spawn plaza, until jobs
-- let players earn their own in Build 29.
const SHARED_CARS = {
	{ Id = "Sports", X = -1178, Z = -1189 },
	{ Id = "Sedan", X = -1204, Z = -1193 },
	{ Id = "Pickup", X = -1180, Z = -1207 },
	{ Id = "Van", X = -1206, Z = -1211 },
}
-- One free boat on the mainland and one at each island, so nobody is left stranded.
const SHARED_BOATS = {
	"MAR-BS-05",
	"BCH-BS-05",
	"BCH-BS-41",
	"LUX-BS-10",
	"RST-BS-02",
	"FSH-BS-03",
	"MNG-BS-02",
	"RMT-BS-01",
	"PRI-BS-02",
}
-- Toward the avenue at the street's west end.
const HEADING = Vector3.new(-102, 0, -16)
const USE_DISTANCE = 13
const RETURN_SECONDS = 120
const CHECK_SECONDS = 2
-- The sea's surface is at 0.
const SUNK_Y = -2

local Module = {}

local function getModel(name: string): Model?
	-- The model files stay out of the public repository, so a fresh clone has no cars.
	local mapTools = ServerScriptService:FindFirstChild("MapTools")
	local props = mapTools and mapTools:FindFirstChild("Props")
	return props and props:FindFirstChild(name) :: Model?
end

-- Copies of every car for screens to show, since clients can't see the originals.
local function sharePreviews()
	local folder = Instance.new("Folder")
	folder.Name = "VehiclePreviews"
	for id, vehicle in VehicleCatalog.Vehicles do
		local template = getModel(vehicle.Model)
		if template then
			local preview = template:Clone()
			preview.Name = id
			preview.Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage
end

local function findGround(x: number, z: number): CFrame
	local hit = workspace:Raycast(Vector3.new(x, 40, z), -Vector3.yAxis * 80)
	local position = if hit then hit.Position else Vector3.new(x, 11, z)
	return CFrame.lookAlong(position, HEADING)
end

local function shareAsync(id: string, interaction: string, home: CFrame)
	local model = VehicleServerService:Spawn(id, home)
	if not model then
		return
	end
	model:SetAttribute("Interaction", interaction)
	model:SetAttribute("ObjectText", model.Name)
	CollectionService:AddTag(model, "Interactable")
	local idleFor = 0
	while model.Parent do
		task.wait(CHECK_SECONDS)
		local place = model:GetPivot()
		if place.Y < SUNK_Y then
			VehicleServerService:Park(model, home)
		elseif VehicleServerService:IsOccupied(model) then
			idleFor = 0
		elseif (place.Position - home.Position).Magnitude > 10 then
			idleFor += CHECK_SECONDS
			if idleFor >= RETURN_SECONDS then
				idleFor = 0
				VehicleServerService:Park(model, home)
			end
		end
	end
end

function Module:Init()
	VehicleServerService:Configure({
		GetDefinition = function(id)
			return VehicleCatalog.Vehicles[id]
		end,
		GetTemplate = function(id)
			return getModel(VehicleCatalog.Vehicles[id].Model)
		end,
		DefaultWheels = VehicleCatalog.DefaultWheels,
	})
	local function enter(player: Player, target: Instance): string?
		local didEnter = VehicleServerService:Enter(player, target :: Model)
		return if didEnter then nil else "There's no free seat."
	end
	InteractionServerService:Register("Vehicle", {
		ActionText = "Get in",
		ObjectText = "Car",
		MaxDistance = USE_DISTANCE,
		Use = enter,
	})
	InteractionServerService:Register("Boat", {
		ActionText = "Board",
		ObjectText = "Boat",
		MaxDistance = VehicleCatalog.BoardDistance,
		Use = enter,
	})
end

function Module:Start()
	sharePreviews()
	for _, car in SHARED_CARS do
		task.spawn(shareAsync, car.Id, "Vehicle", findGround(car.X, car.Z))
	end
	for _, berth in CollectionService:GetTagged("BoatSpawn") do
		if table.find(SHARED_BOATS, berth:GetAttribute("SpawnId") :: string) then
			task.spawn(shareAsync, "Speedboat", "Boat", berth:GetPivot())
		end
	end
end

return Module

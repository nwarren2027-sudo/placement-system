--!strict

-- Marks what the clients bring to life, and gives them the cars.

const CollectionService = game:GetService("CollectionService")
const PhysicsService = game:GetService("PhysicsService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")

const CityLifeCatalog = require("./CityLifeCatalog")

local Module = {}

local function shareVehicles()
	local folder = Instance.new("Folder")
	folder.Name = CityLifeCatalog.VehicleFolder
	-- The model files stay out of the public repository, so a fresh clone has no cars.
	local mapTools = ServerScriptService:FindFirstChild("MapTools")
	local props = mapTools and mapTools:FindFirstChild("Props")
	for _, name in CityLifeCatalog.Vehicles do
		local template = props and props:FindFirstChild(name)
		if template then
			template:Clone().Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage
end

function Module:Init()
	shareVehicles()
	const GROUP = CityLifeCatalog.CollisionGroup
	PhysicsService:RegisterCollisionGroup(GROUP)
	PhysicsService:CollisionGroupSetCollidable(GROUP, "Default", false)
	PhysicsService:CollisionGroupSetCollidable(GROUP, GROUP, false)
	local city = workspace:FindFirstChild("SolmareBay")
	if not city then
		return
	end
	for _, model in city:QueryDescendants("Model") do
		if CityLifeCatalog.Seats[model.Name] then
			CollectionService:AddTag(model, CityLifeCatalog.SeatTag)
		elseif model.Name == "TrafficSignal" then
			CollectionService:AddTag(model, CityLifeCatalog.SignalTag)
		end
	end
end

return Module

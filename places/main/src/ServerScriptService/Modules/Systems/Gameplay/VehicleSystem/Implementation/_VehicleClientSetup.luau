--!strict

const HudClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/HudClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const VehicleCatalog = require("./VehicleCatalog")
const VehicleClientService = require("../SystemPackage/VehicleClientService")
const VehiclePhysics = require("../SystemPackage/VehiclePhysics")

const MPH_PER_SPEED = 0.626
const UPDATE_SECONDS = 1 / 15

local Module = {}

local function showSpeedAsync()
	-- Just above the health and stamina bars.
	local cluster = HudClientService:CreateCluster(
		"Speed",
		Vector2.new(0.5, 1),
		Vector2.new(170, 34),
		Vector2.new(0, -26)
	)
	cluster.BackgroundColor3 = Panel.PanelColor
	cluster.BackgroundTransparency = 0.25
	Panel.create("UICorner", {}, cluster)
	local label = Panel.createLabel({ Size = UDim2.fromScale(1, 1), TextSize = 20 }, cluster)
	while true do
		local speed = VehicleClientService:GetSpeed()
		cluster.Visible = speed ~= nil
		if speed then
			local model = VehicleClientService:GetModel()
			local condition = model and model:GetAttribute("Condition")
			local speedText = `{math.round(speed * MPH_PER_SPEED)} mph`
			label.Text = if condition then `{speedText}   🔧 {condition}%` else speedText
		end
		task.wait(UPDATE_SECONDS)
	end
end

function Module:Init()
	VehicleClientService:Configure(function(id, model)
		local vehicle = VehicleCatalog.Vehicles[id]
		return vehicle
			and VehiclePhysics.tune(vehicle.Handling, {
				Engine = (model:GetAttribute("Engine") or 0) :: number,
				Brakes = (model:GetAttribute("Brakes") or 0) :: number,
				Tires = (model:GetAttribute("Tires") or 0) :: number,
				Condition = (model:GetAttribute("Condition") or 100) :: number,
			})
	end)
	task.spawn(showSpeedAsync)
end

return Module

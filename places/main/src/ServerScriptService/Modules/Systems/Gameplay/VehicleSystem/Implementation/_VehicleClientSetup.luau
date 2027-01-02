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
	local cluster = HudClientService:CreateCluster(
		"Speed",
		Vector2.new(1, 1),
		Vector2.new(150, 58),
		nil,
		{ Corner = Vector2.new(0.5, 1), Offset = Vector2.zero }
	)
	cluster.BackgroundColor3 = Panel.PanelColor
	cluster.BackgroundTransparency = 0.12
	Panel.create("UICorner", {}, cluster)
	Panel.create("UIStroke", { Color = Panel.AccentColor, Thickness = 1.5 }, cluster)
	local speedLabel = Panel.createLabel({
		Position = UDim2.fromOffset(8, 4),
		Size = UDim2.fromOffset(84, 36),
		TextSize = 38,
		TextWrapped = false,
		Font = Panel.BoldFont,
	}, cluster)
	local unitLabel = Panel.createLabel({
		Text = "MPH",
		Position = UDim2.fromOffset(8, 38),
		Size = UDim2.fromOffset(84, 16),
		TextSize = 14,
		TextColor3 = Panel.MutedColor,
	}, cluster)
	local conditionLabel = Panel.createLabel({
		Position = UDim2.fromOffset(92, 8),
		Size = UDim2.fromOffset(54, 42),
		Font = Panel.BoldFont,
	}, cluster)
	while true do
		local speed = VehicleClientService:GetSpeed()
		cluster.Visible = speed ~= nil
		if speed then
			local model = VehicleClientService:GetModel()
			local condition = model and model:GetAttribute("Condition")
			speedLabel.Text = string.format("%03d", math.round(speed * MPH_PER_SPEED))
			conditionLabel.Text = if condition then `🔧\n{condition}%` else ""
			-- Boats don't wear, so the speed takes the whole box.
			local width = if condition then 84 else 134
			speedLabel.Size = UDim2.fromOffset(width, 36)
			unitLabel.Size = UDim2.fromOffset(width, 16)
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

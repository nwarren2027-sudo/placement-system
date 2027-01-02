--!strict

-- A picture of a car on a screen. Client only.

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const VehicleCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/Implementation/VehicleCatalog"
)
const VehicleLook = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/SystemPackage/VehicleLook"
)

const VIEW_DIRECTION = Vector3.new(-0.75, 0.35, -1).Unit
const VIEW_DISTANCE = 30
-- As a share of a boat's length.
const BOAT_DISTANCE = 2.1

local Module = {}

function Module.create(position: UDim2, size: UDim2, parent: Instance): ViewportFrame
	local view = Panel.create("ViewportFrame", {
		Position = position,
		Size = size,
		BackgroundColor3 = Panel.TileColor,
		Ambient = Color3.fromRGB(170, 170, 170),
		LightDirection = Vector3.new(0.6, -1, 0.8),
	}, parent)
	Panel.create("UICorner", {}, view)
	return view
end

-- Shows a car with this look. wheelsFrom is the car its wheels come from.
function Module.show(
	view: ViewportFrame,
	modelId: string,
	look: VehicleLook.Look,
	wheelsFrom: string?
)
	local old = view:FindFirstChildOfClass("Model")
	if old then
		old:Destroy()
	end
	local previews = ReplicatedStorage:FindFirstChild("VehiclePreviews")
	local source = previews and previews:FindFirstChild(modelId)
	local wheelSource = previews
		and previews:FindFirstChild(wheelsFrom or VehicleCatalog.DefaultWheels)
	if not source or not wheelSource then
		return
	end
	local model = source:Clone() :: Model
	local vehicle = VehicleCatalog.Vehicles[modelId]
	VehicleLook.dress(model, vehicle.WheelSpots, look, wheelSource :: Model)
	model:PivotTo(CFrame.identity)
	model.Parent = view
	local camera = view.CurrentCamera or Instance.new("Camera")
	-- Cars are all seen from as far away, so that bigger ones look bigger.
	local distance = if vehicle.Hull then vehicle.Hull.Z * BOAT_DISTANCE else VIEW_DISTANCE
	local middle = Vector3.yAxis * distance * 0.073
	camera.FieldOfView = 18.5
	camera.CFrame = CFrame.lookAt(middle + VIEW_DIRECTION * distance, middle)
	camera.Parent = view
	view.CurrentCamera = camera
end

return Module

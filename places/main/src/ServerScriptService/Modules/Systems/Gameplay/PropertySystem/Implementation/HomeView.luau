--!strict

-- A picture of a building on a screen, as it stands on the map. Client only.

const CollectionService = game:GetService("CollectionService")

const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const FIELD_OF_VIEW = 32
-- From the way in, off to one side and up a little.
const TURN, LIFT = math.rad(28), 0.28
const SUNSET = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(92, 88, 168)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(226, 138, 168)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(252, 190, 146)),
})

local Module = {}

function Module.create(position: UDim2, size: UDim2, parent: Instance): ViewportFrame
	local sky = Panel.create("Frame", {
		Position = position,
		Size = size,
		BackgroundColor3 = Color3.new(1, 1, 1),
	}, parent)
	Panel.create("UICorner", {}, sky)
	Panel.create("UIGradient", { Color = SUNSET, Rotation = 90 }, sky)
	return Panel.create("ViewportFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(176, 164, 176),
		LightColor = Color3.fromRGB(255, 226, 196),
		LightDirection = Vector3.new(0.6, -0.9, 0.5),
	}, sky)
end

local function findEntrance(id: string): PVInstance?
	for _, target in CollectionService:GetTagged("Interactable") do
		local isIts = target:GetAttribute("Property") == id or target:GetAttribute("Business") == id
		if isIts and target:IsA("PVInstance") then
			return target
		end
	end
	return nil
end

-- Shows the property or business, or nothing while its building is too far away to be loaded.
function Module.show(view: ViewportFrame, id: string?)
	view:ClearAllChildren()
	local entrance = id and findEntrance(id)
	local building = entrance and entrance:FindFirstAncestorWhichIsA("Model")
	while building and not building:GetAttribute("BuildingUse") do
		building = building:FindFirstAncestorWhichIsA("Model")
	end
	if not entrance or not building then
		return
	end
	local model = building:Clone()
	for _, item in model:GetDescendants() do
		for _, tag in CollectionService:GetTags(item) do
			CollectionService:RemoveTag(item, tag)
		end
	end
	model.Parent = view
	local box, size = building:GetBoundingBox()
	local out = (entrance:GetPivot().Position - box.Position) * Vector3.new(1, 0, 1)
	local direction = CFrame.Angles(0, TURN, 0) * out.Unit + Vector3.yAxis * LIFT
	local reach = math.max(size.Y, math.min(size.X, size.Z))
	local distance = reach / 2 / math.tan(math.rad(FIELD_OF_VIEW / 2))
		+ math.max(size.X, size.Z) / 5
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	camera.CFrame = CFrame.lookAt(box.Position + direction * distance, box.Position)
	camera.Parent = view
	view.CurrentCamera = camera
end

return Module

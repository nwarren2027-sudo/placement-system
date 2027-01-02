--!strict

--[[
	The crates a raid is about: in front of the headquarters, in someone's arms, or where they
	were dropped.
]]

const CollectionService = game:GetService("CollectionService")

const JobProps =
	require("@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/Implementation/JobProps")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const MODEL, SCALE = "CargoCrate", 0.8
const CAST_HEIGHT = 30

local Module = {}

local models = {} :: { [number]: PVInstance? }

local function onGround(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	local ignored = CollectionService:GetTagged("RaidCrate")
	for _, character in workspace:GetChildren() do
		if character:FindFirstChildOfClass("Humanoid") then
			table.insert(ignored, character)
		end
	end
	params.FilterDescendantsInstances = ignored
	local result = workspace:Raycast(position, Vector3.yAxis * -CAST_HEIGHT, params)
	return if result then result.Position else position
end

function Module.remove(index: number)
	local model = models[index]
	if model then
		models[index] = nil
		model:Destroy()
	end
end

-- position is where it falls from, such as the middle of whoever dropped it.
function Module.place(index: number, position: Vector3, facing: CFrame)
	Module.remove(index)
	local model: PVInstance = JobProps.create(MODEL, CFrame.new())
		-- A fresh clone of the repository has no models.
		or Panel.create("Part", { Size = Vector3.one * 3, Anchored = true }, workspace)
	if model:IsA("Model") then
		model:ScaleTo(SCALE)
	end
	local ground = onGround(position)
	model:PivotTo(CFrame.new(ground) * facing.Rotation)
	local frame, size = (model :: Model):GetBoundingBox()
	model:PivotTo(model:GetPivot() + Vector3.yAxis * (ground.Y + size.Y / 2 - frame.Y))
	model.Name = "RaidCrate"
	model:SetAttribute("Interaction", "RaidCrate")
	model:SetAttribute("CrateIndex", index)
	CollectionService:AddTag(model, "RaidCrate")
	CollectionService:AddTag(model, "Interactable")
	models[index] = model
end

return Module

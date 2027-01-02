--!strict

-- The player's own avatar in a look, on a screen. Client only.

const Players = game:GetService("Players")

const CosmeticTypes = require("../SystemPackage/CosmeticTypes")
const Outfitter = require("./Outfitter")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const VIEW_DIRECTION = Vector3.new(0.35, 0.08, -1).Unit
const HAT_ROOM = 1

export type View = { Show: (look: CosmeticTypes.Look) -> () }

local Module = {}

function Module.create(position: UDim2, size: UDim2, parent: Instance): View
	local frame = Panel.create("ViewportFrame", {
		Position = position,
		Size = size,
		BackgroundColor3 = Panel.TileColor,
		Ambient = Color3.fromRGB(150, 150, 150),
		LightDirection = Vector3.new(-0.5, -0.8, 1),
	}, parent)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, frame)
	-- Layered clothes only fit themselves to a body inside one.
	local world = Panel.create("WorldModel", {}, frame)
	local camera = Panel.create("Camera", { FieldOfView = 20 }, frame)
	frame.CurrentCamera = camera
	local shown = nil :: CosmeticTypes.Look?

	local function buildAsync(look: CosmeticTypes.Look)
		local character = Players.LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not character or not humanoid then
			return
		end
		local own = character:FindFirstChild("OwnAvatar") or humanoid:GetAppliedDescription()
		-- Fails when Roblox's servers don't answer. The last look stays then.
		local isDone, model = pcall(function()
			return Players:CreateHumanoidModelFromDescription(
				Outfitter.compose(own :: HumanoidDescription, look),
				humanoid.RigType
			)
		end)
		-- Another look was picked while this one loaded.
		if not isDone or shown ~= look then
			return
		end
		model:PivotTo(CFrame.identity)
		Outfitter.finish(model, look)
		world:ClearAllChildren()
		model.Parent = world
		-- The handles of layered clothes are not where the clothes are, so only the body counts.
		local low, high = math.huge, -math.huge
		for _, part in model:GetChildren() do
			if part:IsA("BasePart") then
				low = math.min(low, part.Position.Y - part.Size.Y / 2)
				high = math.max(high, part.Position.Y + part.Size.Y / 2)
			end
		end
		-- Hair and hats need room above the head.
		high += HAT_ROOM
		local middle = Vector3.yAxis * (low + high) / 2
		local distance = (high - low) * 3.1
		camera.CFrame = CFrame.lookAt(middle + VIEW_DIRECTION * distance, middle)
	end

	return {
		Show = function(look)
			local copy = table.clone(look)
			shown = copy
			task.spawn(buildAsync, copy)
		end,
	}
end

return Module

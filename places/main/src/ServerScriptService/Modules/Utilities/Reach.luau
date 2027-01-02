--!strict

local Module = {}

-- Where the player stands, or nil while they have no living character.
function Module.getPosition(player: Player): Vector3?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

function Module.isNear(player: Player, position: Vector3?, distance: number): boolean
	local from = Module.getPosition(player)
	return from ~= nil and position ~= nil and (from - position).Magnitude <= distance
end

return Module

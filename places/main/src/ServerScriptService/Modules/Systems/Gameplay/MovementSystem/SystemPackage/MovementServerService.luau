--!strict

const MovementNetwork = require("./MovementNetwork")

local Module = {}

function Module:Init()
	MovementNetwork.SetCrouching.OnServerEvent:Connect(
		function(player: Player, isCrouching: unknown)
			local character = player.Character
			if character and typeof(isCrouching) == "boolean" then
				character:SetAttribute(MovementNetwork.CrouchingAttribute, isCrouching)
			end
		end
	)
end

return Module

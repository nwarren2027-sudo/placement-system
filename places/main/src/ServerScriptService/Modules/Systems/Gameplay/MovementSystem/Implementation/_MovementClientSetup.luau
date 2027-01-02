--!strict

const MovementClientService = require("../SystemPackage/MovementClientService")

local Module = {}

function Module:Init()
	MovementClientService:Enable({
		WalkSpeed = 16,
		SprintSpeed = 26,
		CrouchSpeed = 8,
		Stamina = {
			Max = 100,
			DrainPerSecond = 12.5,
			RefillPerSecond = 20,
			RefillDelay = 1,
			RecoverAt = 25,
		},
	})
end

return Module

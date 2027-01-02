--!strict

const InteractionServerService = require("../SystemPackage/InteractionServerService")

local Module = {}

-- shortcut: the vault only refuses, until the bank heist gives it real work.
function Module:Init()
	InteractionServerService:Register("Vault", {
		ActionText = "Open",
		ObjectText = "Vault",
		MaxDistance = 10,
		CanUse = function()
			return false, "Only bank staff can open the vault."
		end,
		Use = function()
			return nil
		end,
	})
end

return Module

--!strict

const InteractionServerService = require("../SystemPackage/InteractionServerService")

local Module = {}

-- shortcut: these only answer, until banking (Build 21), shops and heists give them real work.
function Module:Init()
	InteractionServerService:Register("ATM", {
		ActionText = "Use",
		ObjectText = "ATM",
		MaxDistance = 8,
		Use = function()
			return "This ATM isn't connected to the bank yet."
		end,
	})
	InteractionServerService:Register("Register", {
		ActionText = "Shop",
		ObjectText = "Checkout",
		MaxDistance = 9,
		Use = function()
			return "This shop isn't open yet."
		end,
	})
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

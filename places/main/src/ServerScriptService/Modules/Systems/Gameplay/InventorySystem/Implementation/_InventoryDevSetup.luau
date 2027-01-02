--!strict

-- Studio only: "/give Burger 3" in the chat adds items, for testing before shops exist.

const InventoryServerService = require("../SystemPackage/InventoryServerService")
const addDevCommand = require("@game/ServerScriptService/Modules/Utilities/addDevCommand")

local Module = {}

function Module:Init()
	addDevCommand("/give", function(player, words)
		if words[2] then
			InventoryServerService:Add(player, words[2], tonumber(words[3]) or 1)
		end
	end)
end

return Module

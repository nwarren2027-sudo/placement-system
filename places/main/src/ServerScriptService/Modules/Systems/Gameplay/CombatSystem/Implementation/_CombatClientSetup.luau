--!strict

const CombatCatalog = require("./CombatCatalog")
const CombatClientService = require("../SystemPackage/CombatClientService")

local Module = {}

function Module:Init()
	CombatClientService:Enable(function()
		return CombatCatalog.Fists.Seconds
	end, CombatCatalog.Sounds)
end

return Module

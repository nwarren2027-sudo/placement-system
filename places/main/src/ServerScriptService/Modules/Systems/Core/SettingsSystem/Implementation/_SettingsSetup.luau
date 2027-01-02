--!strict

const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const SettingsCatalog = require("./SettingsCatalog")
const SettingsServerService = require("../SystemPackage/SettingsServerService")

local Module = {}

function Module:Init()
	SettingsServerService:Configure({
		Settings = SettingsCatalog :: any,
		GetSaved = function(player)
			local data = DataServerService:GetData(player)
			return data and data.Settings
		end,
	})
	DataServerService:ObserveLoaded(function(player)
		SettingsServerService:Refresh(player)
	end)
end

return Module

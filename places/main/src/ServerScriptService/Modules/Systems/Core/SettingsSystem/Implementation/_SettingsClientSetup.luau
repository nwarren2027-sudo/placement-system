--!strict

const SettingsCatalog = require("./SettingsCatalog")
const SettingsClientService = require("../SystemPackage/SettingsClientService")

local Module = {}

function Module:Init()
	SettingsClientService:Configure(SettingsCatalog)
end

return Module

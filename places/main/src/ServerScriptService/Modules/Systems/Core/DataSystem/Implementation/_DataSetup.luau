--!strict

const RunService = game:GetService("RunService")

const DataServerService = require("../SystemPackage/DataServerService")
const ProfileTemplate = require("./ProfileTemplate")

-- Studio keeps its own store, so a playtest can never change a real player's save.
const STORE_NAME = if RunService:IsStudio() then "PlayerDataStudio" else "PlayerData"
-- Tick this attribute on Workspace before pressing Play to see a failed load.
const OFFLINE_ATTRIBUTE = "TestDataOffline"

local Module = {}

function Module:Init()
	DataServerService:Configure({
		StoreName = STORE_NAME,
		Template = ProfileTemplate.Template,
		Migrations = ProfileTemplate.Migrations,
		KickMessages = {
			Unavailable = "Your save couldn't be loaded, so nothing was changed. Please rejoin in a minute.",
			TooNew = "This server is out of date. Your save is safe. Please rejoin to get a new server.",
			BadMigration = "Your save couldn't be updated, so it was left as it was. Please try again later.",
		},
		SessionEndedMessage = "Your save was opened on another server. Please rejoin.",
		IsOffline = function()
			return RunService:IsStudio() and workspace:GetAttribute(OFFLINE_ATTRIBUTE) == true
		end,
	})
end

return Module

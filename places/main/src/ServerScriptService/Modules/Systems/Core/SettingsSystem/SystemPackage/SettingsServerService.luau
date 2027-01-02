--!strict

const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const SettingsNetwork = require("./SettingsNetwork")

export type Config = {
	Settings: { { Name: string, Options: { string } } },
	-- The player's saved options by setting name, or nil while they can't be changed.
	GetSaved: (player: Player) -> { [string]: string }?,
}

local Module = {}

local config = nil :: Config?
local limiter = RateLimiter.new(10)

local function getConfig(): Config
	if not config then
		error("SettingsServerService:Configure must be called first")
	end
	return config
end

--[[
	Sets which settings exist and where they are saved. Call it once, from a setup's
	Init.
]]
function Module:Configure(newConfig: Config)
	config = newConfig
end

-- Sends the player their saved options. Call it once their save has loaded.
function Module:Refresh(player: Player)
	local saved = getConfig().GetSaved(player)
	if saved then
		SettingsNetwork.Loaded:FireClient(player, saved)
	end
end

--[[
	Saves one option a client chose. Only options that exist are kept, so a client
	can't fill the save with anything else.
]]
function Module:HandleRequest(player: Player, name: unknown, option: unknown)
	local saved = getConfig().GetSaved(player)
	if not saved or not limiter:Allow(player) then
		return
	end
	for _, setting in getConfig().Settings do
		if setting.Name == name and table.find(setting.Options, option :: any) then
			saved[setting.Name] = option :: string
		end
	end
end

function Module:Start()
	SettingsNetwork.Request.OnServerEvent:Connect(function(player, name, option)
		Module:HandleRequest(player, name, option)
	end)
end

return Module

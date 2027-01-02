--!strict

const SettingsNetwork = require("./SettingsNetwork")

type Setting = { Name: string, Label: string, Options: { string } }

local Module = {}

local settings = {} :: { Setting }
local chosen = {} :: { [string]: string? }
local listeners = {} :: { () -> () }

local function notify()
	for _, listener in listeners do
		listener()
	end
end

--[[
	Sets which settings exist. Call it once, from a setup's Init.
]]
function Module:Configure(newSettings: { Setting })
	settings = newSettings
end

function Module:GetSettings(): { Setting }
	return settings
end

-- The player's option, or the default when they never chose one.
function Module:Get(name: string): string
	for _, setting in settings do
		if setting.Name == name then
			local option = chosen[name]
			return if option and table.find(setting.Options, option)
				then option
				else setting.Options[1]
		end
	end
	error(`No setting is named {name}`)
end

-- Moves the setting to its next option, and back to the first after the last.
function Module:Cycle(name: string)
	for _, setting in settings do
		if setting.Name == name then
			local index = table.find(setting.Options, Module:Get(name)) :: number
			local option = setting.Options[index % #setting.Options + 1]
			chosen[name] = option
			SettingsNetwork.Request:FireServer(name, option)
			notify()
		end
	end
end

-- Runs the listener now if the settings exist already, and after every change.
function Module:ObserveChanged(listener: () -> ())
	table.insert(listeners, listener)
	if #settings > 0 then
		listener()
	end
end

function Module:Start()
	-- Modules that started observing before Configure ran hear the defaults here.
	notify()
	SettingsNetwork.Loaded.OnClientEvent:Connect(function(saved)
		chosen = saved
		notify()
	end)
end

return Module

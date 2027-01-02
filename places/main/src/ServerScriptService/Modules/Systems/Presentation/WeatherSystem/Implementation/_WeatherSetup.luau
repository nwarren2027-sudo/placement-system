--!strict

const WeatherRules = require("../SystemPackage/WeatherRules")
const WeatherServerService = require("../SystemPackage/WeatherServerService")
const addDevCommand = require("@game/ServerScriptService/Modules/Utilities/addDevCommand")

local Module = {}

-- "/weather Storm" in the chat, in Studio.
function Module:Init()
	addDevCommand("/weather", function(_, words)
		for weather in WeatherRules.Steps do
			if string.lower(weather) == string.lower(words[2] or "") then
				WeatherServerService:Set(weather :: WeatherRules.Weather)
			end
		end
	end)
end

return Module

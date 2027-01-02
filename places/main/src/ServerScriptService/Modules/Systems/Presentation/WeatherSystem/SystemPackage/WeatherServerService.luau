--!strict

--[[
	Decides the city's weather. It is an attribute of Workspace, so everyone has the same
	weather, and nothing is sent while it stays.
]]

const WeatherRules = require("./WeatherRules")

const ATTRIBUTE = "Weather"

local Module = {}

local random = Random.new()
-- Goes up with every change, so that an older wait can tell it is out of date.
local ticket = 0

function Module:Set(weather: WeatherRules.Weather)
	ticket += 1
	local own = ticket
	workspace:SetAttribute(ATTRIBUTE, weather)
	local seconds = WeatherRules.Steps[weather].Seconds
	task.delay(random:NextNumber(seconds.Min, seconds.Max), function()
		if ticket == own then
			Module:Set(WeatherRules.getNext(weather, random:NextNumber()))
		end
	end)
end

function Module:Init()
	Module:Set("Clear")
end

return Module

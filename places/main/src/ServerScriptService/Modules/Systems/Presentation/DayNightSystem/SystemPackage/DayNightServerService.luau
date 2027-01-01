--!strict

const DayNightSharedService = require("./DayNightSharedService")

local Module = setmetatable({}, DayNightSharedService)

function Module:Init()
	workspace:SetAttribute(DayNightSharedService.StartAttribute, workspace:GetServerTimeNow())
end

return Module

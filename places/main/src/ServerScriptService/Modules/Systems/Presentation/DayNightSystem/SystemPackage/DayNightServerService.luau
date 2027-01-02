--!strict

const RunService = game:GetService("RunService")

const DayNightNetwork = require("./DayNightNetwork")
const DayNightSharedService = require("./DayNightSharedService")

const SKIP_HOURS = 3

local Module = setmetatable({}, DayNightSharedService)

-- Moves everyone's clock ahead.
function Module:SkipAhead(hours: number)
	local startedAt = workspace:GetAttribute(DayNightSharedService.StartAttribute) :: number
	workspace:SetAttribute(
		DayNightSharedService.StartAttribute,
		startedAt - hours / 24 * DayNightSharedService.DayLength
	)
end

function Module:Init()
	workspace:SetAttribute(DayNightSharedService.StartAttribute, workspace:GetServerTimeNow())
	DayNightNetwork.SkipAhead.OnServerEvent:Connect(function(player)
		if RunService:IsStudio() or player.UserId == game.CreatorId then
			Module:SkipAhead(SKIP_HOURS)
		end
	end)
end

return Module

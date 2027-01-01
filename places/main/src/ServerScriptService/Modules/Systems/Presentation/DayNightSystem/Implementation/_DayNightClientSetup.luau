--!strict

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")
const UserInputService = game:GetService("UserInputService")

const DayNightClientService = require("../SystemPackage/DayNightClientService")

const SKIP_KEY = Enum.KeyCode.T
const SKIP_HOURS = 3

local Module = {}

-- For looking over the map at any hour. Other players don't get the key.
function Module:Init()
	local isOwner = Players.LocalPlayer.UserId == game.CreatorId
	if not RunService:IsStudio() and not isOwner then
		return
	end
	UserInputService.InputBegan:Connect(function(input, wasHandled)
		if not wasHandled and input.KeyCode == SKIP_KEY then
			DayNightClientService:SkipAhead(SKIP_HOURS)
		end
	end)
end

return Module

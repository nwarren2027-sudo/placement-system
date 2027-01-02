--!strict

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")
const UserInputService = game:GetService("UserInputService")

const DayNightNetwork = require("../SystemPackage/DayNightNetwork")

const SKIP_KEY = Enum.KeyCode.T

local Module = {}

-- For looking over the map at any hour. The server turns other players down.
function Module:Init()
	local isOwner = Players.LocalPlayer.UserId == game.CreatorId
	if not RunService:IsStudio() and not isOwner then
		return
	end
	UserInputService.InputBegan:Connect(function(input, wasHandled)
		if not wasHandled and input.KeyCode == SKIP_KEY then
			DayNightNetwork.SkipAhead:FireServer()
		end
	end)
end

return Module

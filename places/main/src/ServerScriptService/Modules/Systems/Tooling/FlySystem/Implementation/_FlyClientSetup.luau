--!strict

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")

const FlyClientService = require("../SystemPackage/FlyClientService")

local Module = {}

function Module:Init()
	local isOwner = Players.LocalPlayer.UserId == game.CreatorId
	if RunService:IsStudio() or isOwner then
		FlyClientService:Enable()
	end
end

return Module

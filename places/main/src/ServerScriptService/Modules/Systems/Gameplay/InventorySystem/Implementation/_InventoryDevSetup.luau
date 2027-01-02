--!strict

-- Studio only: "/give Burger 3" in the chat adds items, for testing before shops exist.

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")
const TextChatService = game:GetService("TextChatService")

const InventoryServerService = require("../SystemPackage/InventoryServerService")

local Module = {}

function Module:Init()
	if not RunService:IsStudio() then
		return
	end
	local command = Instance.new("TextChatCommand")
	command.Name = "DevGive"
	command.PrimaryAlias = "/give"
	command.Triggered:Connect(function(source, text)
		local player = Players:GetPlayerByUserId(source.UserId)
		local words = string.split(text, " ")
		if player and words[2] then
			InventoryServerService:Add(player, words[2], tonumber(words[3]) or 1)
		end
	end)
	command.Parent = TextChatService
end

return Module

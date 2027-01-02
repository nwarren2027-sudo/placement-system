--!strict

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")
const TextChatService = game:GetService("TextChatService")

-- Adds a chat command for testing, such as "/set". It only exists in Studio. The first of
-- the words is the command itself.
local function addDevCommand(alias: string, run: (player: Player, words: { string }) -> ())
	if not RunService:IsStudio() then
		return
	end
	local command = Instance.new("TextChatCommand")
	command.Name = `Dev{alias}`
	command.PrimaryAlias = alias
	command.Triggered:Connect(function(source, text)
		local player = Players:GetPlayerByUserId(source.UserId)
		if player then
			run(player, string.split(text, " "))
		end
	end)
	command.Parent = TextChatService
end

return addDevCommand

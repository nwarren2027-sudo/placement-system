--!strict

-- Studio only: shows the tester's own save on screen and lets them change it from the chat, until
-- the real systems that change it exist.

const HttpService = game:GetService("HttpService")
const Players = game:GetService("Players")
const RunService = game:GetService("RunService")
const TextChatService = game:GetService("TextChatService")

const DataServerService = require("../SystemPackage/DataServerService")

const REFRESH_SECONDS = 0.5

local Module = {}

local function addCommand(alias: string, run: (player: Player, words: { string }) -> ())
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

-- "/set Currency.Cash 500" changes one value that is already in the save, keeping its type.
local function setValue(player: Player, words: { string })
	local target = DataServerService:GetData(player)
	local path = string.split(words[2] or "", ".")
	local key = table.remove(path) :: string
	for _, name in path do
		target = if typeof(target) == "table" then target[name] else nil
	end
	if typeof(target) ~= "table" then
		return
	end
	local value: any = words[3]
	if typeof(target[key]) == "number" then
		value = tonumber(value)
	elseif typeof(target[key]) ~= "string" then
		return
	end
	if value ~= nil and value == value then
		target[key] = value
	end
end

local function showSaveAsync(player: Player)
	local gui = Instance.new("ScreenGui")
	gui.Name = "DevSaveView"
	gui.ResetOnSpawn = false
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(1, 0)
	label.Position = UDim2.new(1, -8, 0, 8)
	label.Size = UDim2.fromOffset(330, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 0.35
	label.BackgroundColor3 = Color3.new()
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextSize = 11
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	while player.Parent == Players do
		local data = DataServerService:GetData(player)
		local storage = if DataServerService:IsPersistent()
			then "saved to Roblox"
			else "NOT kept after Stop (Studio API access is off)"
		local lines = {}
		for name, section in data or {} do
			if name == "Currency" then
				section = { Cash = section.Cash, Bank = section.Bank }
			end
			-- The bag screen already shows the inventory, and it would fill this view.
			if name ~= "Inventory" then
				table.insert(lines, `{name}: {HttpService:JSONEncode(section)}`)
			end
		end
		table.sort(lines)
		table.insert(lines, 1, `Studio test save, {storage}. Chat: /set Currency.Cash 500`)
		label.Text = table.concat(lines, "\n")
		task.wait(REFRESH_SECONDS)
	end
end

function Module:Init()
	if not RunService:IsStudio() then
		return
	end
	addCommand("/set", setValue)
	DataServerService:ObserveLoaded(showSaveAsync)
end

return Module

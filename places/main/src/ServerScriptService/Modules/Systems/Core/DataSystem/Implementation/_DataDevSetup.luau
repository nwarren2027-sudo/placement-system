--!strict

-- Studio only: shows the tester's own save on screen and lets them change it from the chat, until
-- the real systems that change it exist.

const HttpService = game:GetService("HttpService")
const Players = game:GetService("Players")
const RunService = game:GetService("RunService")

const DataServerService = require("../SystemPackage/DataServerService")
const addDevCommand = require("@game/ServerScriptService/Modules/Utilities/addDevCommand")

const REFRESH_SECONDS = 0.5
-- The full save covers too much of the screen to show all the time.
const OPEN_ATTRIBUTE = "DevSaveOpen"

local Module = {}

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

local function toggleSave(player: Player)
	player:SetAttribute(OPEN_ATTRIBUTE, not player:GetAttribute(OPEN_ATTRIBUTE))
end

local function showSaveAsync(player: Player)
	local gui = Instance.new("ScreenGui")
	gui.Name = "DevSaveView"
	gui.ResetOnSpawn = false
	local label = Instance.new("TextLabel")
	-- Between the minimap and the health bars.
	label.AnchorPoint = Vector2.new(0, 1)
	label.Position = UDim2.new(0, 8, 1, -134)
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
		local isOpen = player:GetAttribute(OPEN_ATTRIBUTE)
		for name, section in if isOpen and data then data else {} do
			if name == "Currency" then
				section = { Cash = section.Cash, Bank = section.Bank }
			end
			-- The bag and settings screens already show these.
			if name ~= "Inventory" and name ~= "Settings" then
				table.insert(lines, `{name}: {HttpService:JSONEncode(section)}`)
			end
		end
		table.sort(lines)
		table.insert(lines, 1, `Studio test save, {storage}. Chat: /save, /set Currency.Cash 500`)
		label.Text = table.concat(lines, "\n")
		task.wait(REFRESH_SECONDS)
	end
end

function Module:Init()
	if not RunService:IsStudio() then
		return
	end
	addDevCommand("/set", setValue)
	addDevCommand("/save", toggleSave)
	DataServerService:ObserveLoaded(showSaveAsync)
end

return Module

--!strict

const Players = game:GetService("Players")

const InteractionNetwork = require("./InteractionNetwork")

const SHOW_SECONDS = 3

local Module = {}

-- shortcut: one plain message at a time, until the notifications in Build 22.
local function createLabelAsync(): TextLabel
	local gui = Instance.new("ScreenGui")
	gui.Name = "InteractionNotice"
	gui.ResetOnSpawn = false
	-- In front of open screens, since most messages answer a press on one.
	gui.DisplayOrder = 10
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -8)
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
	label.BackgroundTransparency = 0.05
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextSize = 18
	label.Font = Enum.Font.GothamMedium
	label.Visible = false
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 14)
	padding.PaddingRight = UDim.new(0, 14)
	padding.Parent = label
	local corner = Instance.new("UICorner")
	corner.Parent = label
	label.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return label
end

local function listenAsync()
	local label = createLabelAsync()
	local shown = 0
	InteractionNetwork.Notice.OnClientEvent:Connect(function(message: string)
		shown += 1
		local this = shown
		label.Text = message
		label.Visible = true
		task.wait(SHOW_SECONDS)
		if shown == this then
			label.Visible = false
		end
	end)
end

function Module:Init()
	task.spawn(listenAsync)
end

return Module

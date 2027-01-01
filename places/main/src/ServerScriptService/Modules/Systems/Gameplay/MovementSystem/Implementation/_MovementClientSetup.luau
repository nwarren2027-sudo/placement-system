--!strict

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")

const MovementClientService = require("../SystemPackage/MovementClientService")

const NORMAL_COLOR = Color3.fromRGB(120, 220, 255)
const EXHAUSTED_COLOR = Color3.fromRGB(255, 110, 90)

local Module = {}

-- shortcut: a bare bar that hides when full, until the HUD in Build 22 takes it over.
local function showStaminaBar()
	local gui = Instance.new("ScreenGui")
	gui.Name = "StaminaBar"
	gui.ResetOnSpawn = false
	local back = Instance.new("Frame")
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.new(0.5, 0, 1, -24)
	back.Size = UDim2.fromOffset(220, 8)
	back.BackgroundColor3 = Color3.new()
	back.BackgroundTransparency = 0.5
	back.BorderSizePixel = 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.Parent = back
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	RunService.PreRender:Connect(function()
		local fraction, isExhausted = MovementClientService:GetStamina()
		gui.Enabled = fraction < 1
		fill.Size = UDim2.fromScale(fraction, 1)
		fill.BackgroundColor3 = if isExhausted then EXHAUSTED_COLOR else NORMAL_COLOR
	end)
end

function Module:Init()
	MovementClientService:Enable({
		WalkSpeed = 16,
		SprintSpeed = 26,
		CrouchSpeed = 8,
		Stamina = {
			Max = 100,
			DrainPerSecond = 12.5,
			RefillPerSecond = 20,
			RefillDelay = 1,
			RecoverAt = 25,
		},
	})
	task.spawn(showStaminaBar)
end

return Module

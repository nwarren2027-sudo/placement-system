--!strict

const ContextActionService = game:GetService("ContextActionService")
const Players = game:GetService("Players")
const SoundService = game:GetService("SoundService")
const TweenService = game:GetService("TweenService")
const UserInputService = game:GetService("UserInputService")

const CombatNetwork = require("./CombatNetwork")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PunchPose = require("./PunchPose")

const ACTION = "Hit"
const SHOW_DISTANCE = 120
const FLASH_SECONDS, NUMBER_SECONDS = 0.18, 0.7

local Module = {}

local me = Players.LocalPlayer
local getSeconds = nil :: (() -> number)?
local nextSwingAt = 0
local sounds = {} :: { [string]: Sound }

local function isNear(character: Model): boolean
	local camera = workspace.CurrentCamera
	local distance = (character:GetPivot().Position - camera.CFrame.Position).Magnitude
	return distance <= SHOW_DISTANCE
end

local function playSound(name: string, character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local sound = sounds[name]:Clone()
	sound.PlaybackSpeed = 0.9 + math.random() * 0.2
	sound.Parent = root
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
end

local function showSwing(character: Model)
	PunchPose.play(character)
	playSound("Swing", character)
end

local function showHit(character: Model, damage: number)
	playSound("Hit", character)
	local flash = Instance.new("Highlight")
	flash.FillColor = Color3.new(1, 1, 1)
	flash.FillTransparency = 0.35
	flash.OutlineTransparency = 1
	flash.DepthMode = Enum.HighlightDepthMode.Occluded
	flash.Parent = character
	TweenService:Create(flash, TweenInfo.new(FLASH_SECONDS), { FillTransparency = 1 }):Play()
	task.delay(FLASH_SECONDS, flash.Destroy, flash)

	local gui = Panel.create("BillboardGui", {
		Size = UDim2.fromOffset(90, 40),
		StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0),
		AlwaysOnTop = true,
		Adornee = character:FindFirstChild("HumanoidRootPart"),
	}, character)
	local label = Panel.createLabel({
		Text = `-{damage}`,
		Size = UDim2.fromScale(1, 1),
		TextSize = 26,
		TextColor3 = Panel.MoneyColor,
		TextStrokeTransparency = 0.2,
		Font = Panel.BoldFont,
	}, gui)
	local timing = TweenInfo.new(NUMBER_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(label, timing, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	if not game:GetService("GuiService").ReducedMotionEnabled then
		TweenService:Create(gui, timing, { StudsOffsetWorldSpace = Vector3.new(0, 5, 0) }):Play()
	end
	task.delay(NUMBER_SECONDS, gui.Destroy, gui)
end

local function onSwing(_: string, state: Enum.UserInputState)
	local character = me.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		state ~= Enum.UserInputState.Begin
		or not character
		or not humanoid
		or humanoid.Health <= 0
		or humanoid.SeatPart
		or humanoid.PlatformStand
		or Panel.isAnyOpen()
		or not getSeconds
		or os.clock() < nextSwingAt
	then
		return Enum.ContextActionResult.Pass
	end
	nextSwingAt = os.clock() + getSeconds()
	-- Shown at once. The server decides what it hits.
	showSwing(character)
	CombatNetwork.Swing:FireServer()
	return Enum.ContextActionResult.Pass
end

-- Left of Jump and above it, next to the Run and Duck buttons.
local function placeTouchButtonAsync()
	while not ContextActionService:GetButton(ACTION) do
		task.wait(0.2)
	end
	local camera = workspace.CurrentCamera
	local screen = camera and camera.ViewportSize or Vector2.zero
	local isSmall = math.min(screen.X, screen.Y) <= 500
	local jump = if isSmall then Vector2.new(-95, -90) else Vector2.new(-170, -210)
	ContextActionService:SetPosition(ACTION, UDim2.new(1, jump.X - 52, 1, jump.Y - 52))
end

--[[
	Turns on hitting (Q, right trigger, or the fist button) for this player. getSwingSeconds
	is the time from one swing to the next with what they hold.
]]
function Module:Enable(getSwingSeconds: () -> number, soundIds: { Swing: string, Hit: string })
	getSeconds = getSwingSeconds
	for name, id in soundIds :: { [string]: string } do
		local sound = Instance.new("Sound")
		sound.Name = `Combat{name}`
		sound.SoundId = id
		sound.Volume = 0.5
		sound.RollOffMaxDistance = SHOW_DISTANCE
		sound.Parent = SoundService
		sounds[name] = sound
	end
	PunchPose.start()
	ContextActionService:BindAction(ACTION, onSwing, true, Enum.KeyCode.Q, Enum.KeyCode.ButtonR2)
	ContextActionService:SetTitle(ACTION, "👊")
	if UserInputService.TouchEnabled then
		task.spawn(placeTouchButtonAsync)
	end
	CombatNetwork.Swung.OnClientEvent:Connect(function(character: Model?)
		if character and character ~= me.Character and isNear(character) then
			showSwing(character)
		end
	end)
	CombatNetwork.Struck.OnClientEvent:Connect(function(character: Model?, damage: number)
		if character and isNear(character) then
			showHit(character, damage)
		end
	end)
end

return Module

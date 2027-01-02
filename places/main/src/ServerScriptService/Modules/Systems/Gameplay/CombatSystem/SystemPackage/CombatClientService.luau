--!strict

const ContextActionService = game:GetService("ContextActionService")
const Players = game:GetService("Players")
const SoundService = game:GetService("SoundService")
const TweenService = game:GetService("TweenService")
const UserInputService = game:GetService("UserInputService")

const CombatNetwork = require("./CombatNetwork")
const CombatTypes = require("./CombatTypes")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PunchPose = require("./PunchPose")

const ACTION = "Hit"
const SHOW_DISTANCE = 120
const FLASH_SECONDS, NUMBER_SECONDS, SHOT_SECONDS = 0.18, 0.7, 0.16
const SHOT_WIDTH = 0.22
const ARMOR_COLOR = Color3.fromRGB(126, 200, 240)

local Module = {}

local me = Players.LocalPlayer
local getAttack = nil :: ((character: Model) -> CombatTypes.Attack)?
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
	if getAttack then
		local attack = getAttack(character)
		PunchPose.play(character, attack.Style, attack.Windup)
		playSound(attack.Sound, character)
	end
end

local function showShot(character: Model, finish: Vector3, color: Color3)
	local tool = character:FindFirstChildOfClass("Tool")
	local handle = tool and tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return
	end
	local start = (handle.CFrame * CFrame.new(0, 0.3, -handle.Size.Z / 2)).Position
	local beam = Instance.new("Part")
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = color
	beam.Size = Vector3.new(SHOT_WIDTH, SHOT_WIDTH, (finish - start).Magnitude)
	beam.CFrame = CFrame.lookAt(start:Lerp(finish, 0.5), finish)
	beam.Parent = workspace
	TweenService:Create(beam, TweenInfo.new(SHOT_SECONDS), { Transparency = 1 }):Play()
	task.delay(SHOT_SECONDS, beam.Destroy, beam)
end

local function showHit(character: Model, damage: number, isBlocked: boolean)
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
		TextColor3 = if isBlocked then ARMOR_COLOR else Panel.MoneyColor,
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

-- Turns to where the camera looks, which is where a shot goes.
local function aim(character: Model): Vector3?
	local root = character:FindFirstChild("HumanoidRootPart")
	local look = workspace.CurrentCamera.CFrame.LookVector * Vector3.new(1, 0, 1)
	if not root or not root:IsA("BasePart") or look.Magnitude < 0.01 then
		return nil
	end
	root.CFrame = CFrame.lookAlong(root.Position, look)
	return look.Unit
end

-- Swings, if the player can right now.
function Module:Swing()
	local character = me.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		not character
		or not humanoid
		or humanoid.Health <= 0
		or humanoid.SeatPart
		or humanoid.PlatformStand
		or Panel.isAnyOpen()
		or not getAttack
		or os.clock() < nextSwingAt
	then
		return
	end
	local attack = getAttack(character)
	nextSwingAt = os.clock() + attack.Seconds
	local direction = if attack.Beam then aim(character) else nil
	-- Shown at once. The server decides what it hits.
	showSwing(character)
	CombatNetwork.Swing:FireServer(direction)
end

local function onSwing(_: string, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		Module:Swing()
	end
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
	Turns on hitting (Q, right trigger, or the fist button) for this player. findAttack
	tells what a character swings with, and soundIds has a sound for each attack and Hit.
]]
function Module:Enable(
	findAttack: (character: Model) -> CombatTypes.Attack,
	soundIds: { [string]: string }
)
	getAttack = findAttack
	for name, id in soundIds do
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
	CombatNetwork.Struck.OnClientEvent:Connect(
		function(character: Model?, damage: number, isBlocked)
			if character and isNear(character) then
				showHit(character, damage, isBlocked)
			end
		end
	)
	CombatNetwork.Shot.OnClientEvent:Connect(function(character: Model?, finish, color)
		if character and isNear(character) then
			showShot(character, finish, color)
		end
	end)
end

return Module

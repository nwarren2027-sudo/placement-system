--!strict

const ContextActionService = game:GetService("ContextActionService")
const Players = game:GetService("Players")
const RunService = game:GetService("RunService")
const UserInputService = game:GetService("UserInputService")

const CrouchPose = require("./CrouchPose")
const MovementNetwork = require("./MovementNetwork")
const StaminaMeter = require("./StaminaMeter")

export type Settings = {
	WalkSpeed: number,
	SprintSpeed: number,
	CrouchSpeed: number,
	Stamina: StaminaMeter.Settings,
}

const SPRINT_ACTION = "Sprint"
const CROUCH_ACTION = "Crouch"
-- Room a standing character needs above the middle of their body.
const HEADROOM = 2.6
const HEAD_RADIUS = 0.8

local settings = nil :: Settings?
local stamina = nil :: StaminaMeter.StaminaMeter?
local wantsSprint = false
-- Keyboard sprint is held. Gamepad and touch sprint is tapped, and lasts until the player stops.
local isSprintHeld = false
local isCrouching = false
local standingHipHeight = 0

local Module = {}

local function getHumanoid(): Humanoid?
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 and humanoid.RootPart then
		return humanoid
	end
	return nil
end

local function hasRoomToStand(humanoid: Humanoid): boolean
	local root = humanoid.RootPart :: BasePart
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { humanoid.Parent :: Instance }
	params.RespectCanCollide = true
	local up = Vector3.yAxis * (HEADROOM + standingHipHeight * CrouchPose.Drop)
	return workspace:Spherecast(root.Position, HEAD_RADIUS, up, params) == nil
end

local function setCrouching(humanoid: Humanoid, newValue: boolean)
	if newValue == isCrouching then
		return
	end
	if newValue then
		standingHipHeight = humanoid.HipHeight
		humanoid.HipHeight = standingHipHeight * (1 - CrouchPose.Drop)
	else
		if not hasRoomToStand(humanoid) then
			return
		end
		humanoid.HipHeight = standingHipHeight
	end
	isCrouching = newValue
	local character = humanoid.Parent :: Instance
	-- Set here too, so the player sees their own crouch without waiting for the server.
	character:SetAttribute(MovementNetwork.CrouchingAttribute, newValue)
	MovementNetwork.SetCrouching:FireServer(newValue)
end

local function onSprint(_: string, state: Enum.UserInputState, input: InputObject)
	isSprintHeld = input.UserInputType == Enum.UserInputType.Keyboard
	if isSprintHeld then
		wantsSprint = state == Enum.UserInputState.Begin
	elseif state == Enum.UserInputState.Begin then
		wantsSprint = not wantsSprint
	end
	return Enum.ContextActionResult.Pass
end

local function onCrouch(_: string, state: Enum.UserInputState)
	local humanoid = getHumanoid()
	if state == Enum.UserInputState.Begin and humanoid and not humanoid.PlatformStand then
		local isOnGround = humanoid.FloorMaterial ~= Enum.Material.Air
		setCrouching(humanoid, isOnGround and not isCrouching)
	end
	return Enum.ContextActionResult.Pass
end

local function step(deltaTime: number)
	local humanoid = getHumanoid()
	if not humanoid or not settings or not stamina then
		return
	end
	local isMoving = humanoid.MoveDirection.Magnitude > 0.1
	if not isMoving and not isSprintHeld then
		wantsSprint = false
	end
	local state = humanoid:GetState()
	local isSwimming = state == Enum.HumanoidStateType.Swimming
	if isCrouching and (wantsSprint or isSwimming or state == Enum.HumanoidStateType.Jumping) then
		setCrouching(humanoid, false)
	end
	local canSprint = isMoving
		and not isCrouching
		and not humanoid.PlatformStand
		and not humanoid.Sit
	local isSprinting = stamina:Step(deltaTime, wantsSprint and canSprint)
	humanoid.WalkSpeed = if isSprinting
		then settings.SprintSpeed
		elseif isCrouching then settings.CrouchSpeed
		else settings.WalkSpeed
end

-- Roblox puts both buttons where they cover Jump, so they go to its left and above it instead.
local function placeTouchButtonsAsync()
	-- A position set before the button exists is lost.
	while not ContextActionService:GetButton(CROUCH_ACTION) do
		task.wait(0.2)
	end
	local camera = workspace.CurrentCamera
	local screen = camera and camera.ViewportSize or Vector2.zero
	-- The Jump button's own corner offset, which depends on the screen size.
	local isSmall = math.min(screen.X, screen.Y) <= 500
	local jump = if isSmall then Vector2.new(-95, -90) else Vector2.new(-170, -210)
	ContextActionService:SetPosition(SPRINT_ACTION, UDim2.new(1, jump.X - 56, 1, jump.Y + 12))
	ContextActionService:SetPosition(CROUCH_ACTION, UDim2.new(1, jump.X + 12, 1, jump.Y - 56))
end

local function onCharacterAdded()
	wantsSprint = false
	isCrouching = false
	if settings then
		stamina = StaminaMeter.new(settings.Stamina)
	end
end

--[[
	The player's stamina from 0 to 1, and whether they ran out and must recover.
]]
function Module:GetStamina(): (number, boolean)
	if not stamina then
		return 1, false
	end
	return stamina:GetFraction(), stamina:IsExhausted()
end

--[[
	Turns on sprinting (Left Shift, left stick press, or the Run button) and
	crouching (C, B, or the Duck button) for this player.
]]
function Module:Enable(newSettings: Settings)
	settings = newSettings
	onCharacterAdded()
	Players.LocalPlayer.CharacterAdded:Connect(onCharacterAdded)
	ContextActionService:BindAction(
		SPRINT_ACTION,
		onSprint,
		true,
		Enum.KeyCode.LeftShift,
		Enum.KeyCode.ButtonL3
	)
	ContextActionService:SetTitle(SPRINT_ACTION, "Run")
	ContextActionService:BindAction(
		CROUCH_ACTION,
		onCrouch,
		true,
		Enum.KeyCode.C,
		Enum.KeyCode.ButtonB
	)
	ContextActionService:SetTitle(CROUCH_ACTION, "Duck")
	if UserInputService.TouchEnabled then
		task.spawn(placeTouchButtonsAsync)
	end
	RunService.PreSimulation:Connect(step)
end

return Module

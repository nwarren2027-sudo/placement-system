--!strict

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")
const UserInputService = game:GetService("UserInputService")

const TOGGLE_KEY = Enum.KeyCode.F
const SPEED = 250 -- studs per second
const FAST_SPEED = 1500
-- Passing through the ground must not reach the height where characters die.
const LOWEST_Y = -30
const DIRECTIONS: { [Enum.KeyCode]: Vector3 } = {
	[Enum.KeyCode.W] = -Vector3.zAxis,
	[Enum.KeyCode.S] = Vector3.zAxis,
	[Enum.KeyCode.A] = -Vector3.xAxis,
	[Enum.KeyCode.D] = Vector3.xAxis,
}

local flight: RBXScriptConnection? = nil

local Module = {}

local function getCharacter(): (Model?, Humanoid?, BasePart?)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return character, humanoid, humanoid and humanoid.RootPart
end

local function getVelocity(camera: Camera): Vector3
	if UserInputService:GetFocusedTextBox() then
		return Vector3.zero
	end
	local move = Vector3.zero
	for key, direction in DIRECTIONS do
		if UserInputService:IsKeyDown(key) then
			move += camera.CFrame:VectorToWorldSpace(direction)
		end
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.E) then
		move += Vector3.yAxis
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.Q) then
		move -= Vector3.yAxis
	end
	if move.Magnitude < 0.01 then
		return Vector3.zero
	end
	local isFast = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
	return move.Unit * (if isFast then FAST_SPEED else SPEED)
end

local function fly(deltaTime: number)
	local character, humanoid, root = getCharacter()
	local camera = workspace.CurrentCamera
	if not character or not humanoid or not root or not camera or humanoid.Health <= 0 then
		Module:Stop()
		return
	end
	-- The humanoid turns collision back on each step.
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end
	humanoid.PlatformStand = true
	local velocity = getVelocity(camera)
	local position = root.Position
	if position.Y < LOWEST_Y then
		position = Vector3.new(position.X, LOWEST_Y, position.Z)
	end
	local look = camera.CFrame.LookVector
	root.CFrame = CFrame.lookAlong(position, Vector3.new(look.X, 0, look.Z))
	-- Gravity still pulls during the step, which would sink a hovering player.
	local lift = Vector3.yAxis * workspace.Gravity * deltaTime / 2
	root.AssemblyLinearVelocity = velocity + lift
	root.AssemblyAngularVelocity = Vector3.zero
end

function Module:Stop()
	if not flight then
		return
	end
	flight:Disconnect()
	flight = nil
	local _, humanoid, root = getCharacter()
	if humanoid and root then
		root.AssemblyLinearVelocity = Vector3.zero
		humanoid.PlatformStand = false
	end
end

--[[
	Lets this player fly through anything. F starts and stops, WASD moves where the
	camera looks, E and Q go up and down, and Left Shift goes much faster.
]]
function Module:Enable()
	UserInputService.InputBegan:Connect(function(input, wasHandled)
		if wasHandled or input.KeyCode ~= TOGGLE_KEY then
			return
		end
		if flight then
			Module:Stop()
		else
			local _, humanoid = getCharacter()
			if humanoid then
				-- Otherwise the seat would bring its car along.
				humanoid.Sit = false
			end
			flight = RunService.PreSimulation:Connect(fly)
		end
	end)
end

return Module

--!strict

-- Bends every crouching character's legs on this client. Doing it on the joints needs no uploaded
-- animation, and the walk animation keeps playing on top.

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")

const MovementNetwork = require("./MovementNetwork")

const BLEND_SECONDS = 0.15
const BEND = math.rad(47)
const LEAN = math.rad(18)
const JOINTS: { [string]: number } = {
	LeftHip = BEND,
	RightHip = BEND,
	LeftKnee = -2 * BEND,
	RightKnee = -2 * BEND,
	LeftAnkle = BEND,
	RightAnkle = BEND,
	Waist = -LEAN,
	Neck = LEAN,
}

local Module = {}

-- How much of the standing hip height the bent legs give up.
Module.Drop = 1 - math.cos(BEND)

-- How far into the crouch each posed character is, from 0 to 1.
local amounts = {} :: { [Model]: number? }

local function pose(character: Model, amount: number)
	for _, joint in character:QueryDescendants("AnimationConstraint, Motor6D") do
		local bend = JOINTS[joint.Name]
		if bend then
			local moving = joint :: any
			moving.Transform = CFrame.Angles(bend * amount, 0, 0) * moving.Transform
		end
	end
end

local function step(deltaTime: number)
	for character in amounts do
		if not character.Parent then
			amounts[character] = nil
		end
	end
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if not character then
			continue
		end
		local isCrouching = character:GetAttribute(MovementNetwork.CrouchingAttribute) == true
		local amount = amounts[character] or 0
		local change = deltaTime / BLEND_SECONDS * (if isCrouching then 1 else -1)
		amount = math.clamp(amount + change, 0, 1)
		amounts[character] = if amount > 0 then amount else nil
		if amount > 0 then
			pose(character, amount)
		end
	end
end

function Module:Start()
	-- After animations set the joints and before physics reads them.
	RunService.PreSimulation:Connect(step)
end

return Module

--!strict

-- Swings the arms of every character that punches, on this client. Like the crouch, it
-- moves the joints, so it needs no uploaded animation.

const RunService = game:GetService("RunService")

const SECONDS, PEAK = 0.34, 0.14
const SHOULDER, ELBOW, TWIST = math.rad(95), math.rad(70), math.rad(28)

type Punch = { Start: number, Side: "Left" | "Right" }

local Module = {}

local punches = {} :: { [Model]: Punch? }

-- The hands take turns.
function Module.play(character: Model)
	local last = punches[character]
	punches[character] = {
		Start = os.clock(),
		Side = if last and last.Side == "Right" then "Left" else "Right",
	}
end

local function bend(character: Model, name: string, goal: CFrame, amount: number)
	local joint = character:FindFirstChild(name, true) :: any
	if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
		joint.Transform = joint.Transform:Lerp(goal, amount)
	end
end

local function step()
	local now = os.clock()
	for character, punch in punches :: { [Model]: Punch } do
		local time = now - punch.Start
		if not character.Parent then
			punches[character] = nil
			continue
		elseif time >= SECONDS then
			-- Kept, so the next punch knows which hand this one used.
			continue
		end
		local amount = if time < PEAK then time / PEAK else (SECONDS - time) / (SECONDS - PEAK)
		local out = math.min(time / PEAK, 1)
		local side = punch.Side
		local turn = if side == "Right" then TWIST else -TWIST
		bend(character, `{side}Shoulder`, CFrame.Angles(SHOULDER, 0, 0), amount)
		-- Bent while the hand is pulled in, and straight when it lands.
		bend(character, `{side}Elbow`, CFrame.Angles(ELBOW * (1 - out), 0, 0), amount)
		bend(character, "Waist", CFrame.Angles(0, turn, 0), amount)
		bend(character, "Neck", CFrame.Angles(0, -turn, 0), amount)
	end
end

function Module.start()
	-- After animations set the joints and before physics reads them.
	RunService.PreSimulation:Connect(step)
end

return Module

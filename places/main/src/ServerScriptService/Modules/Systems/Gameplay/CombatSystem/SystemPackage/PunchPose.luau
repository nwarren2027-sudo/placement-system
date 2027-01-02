--!strict

-- Moves the arms of every character that punches, swings, or shoots, on this client. Like the crouch, it
-- moves the joints, so it needs no uploaded animation.

const RunService = game:GetService("RunService")

-- How long the arm takes to come back.
const RETURN_SECONDS = 0.2
const SHOULDER, ELBOW, TWIST = math.rad(95), math.rad(70), math.rad(28)
-- From behind the head to past the front, and how far a shot kicks.
const RAISED, LOWERED, KICK = math.rad(165), math.rad(35), math.rad(120)

type Punch = { Start: number, Side: "Left" | "Right", Style: string, Peak: number }

local Module = {}

local punches = {} :: { [Model]: Punch? }

-- Lands after windup seconds. The hands take turns at punching.
function Module.play(character: Model, style: string, windup: number)
	local last = punches[character]
	punches[character] = {
		Start = os.clock(),
		Side = if last and last.Side == "Right" then "Left" else "Right",
		Style = style,
		Peak = windup,
	}
end

local function bend(character: Model, name: string, goal: CFrame, amount: number)
	local joint = character:FindFirstChild(name, true) :: any
	if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
		joint.Transform = joint.Transform:Lerp(goal, amount)
	end
end

-- What is held is in the right hand.
local function swingHeld(character: Model, punch: Punch, time: number, amount: number)
	if punch.Style == "Shoot" then
		bend(character, "RightShoulder", CFrame.Angles(KICK, 0, 0), amount)
		return
	end
	-- Up for the first half of the windup, and down for the second.
	local down = math.clamp(time / punch.Peak * 2 - 1, 0, 1)
	local angle = RAISED + (LOWERED - RAISED) * down * down
	bend(character, "RightShoulder", CFrame.Angles(angle, 0, 0), math.min(amount * 2, 1))
	bend(character, "Waist", CFrame.Angles(0, TWIST * (1 - 2 * down), 0), amount)
end

local function step()
	local now = os.clock()
	for character, punch in punches :: { [Model]: Punch } do
		local time = now - punch.Start
		local peak, seconds = punch.Peak, punch.Peak + RETURN_SECONDS
		if not character.Parent then
			punches[character] = nil
			continue
		elseif time >= seconds then
			-- Kept, so the next punch knows which hand this one used.
			continue
		end
		local amount = if time < peak then time / peak else (seconds - time) / RETURN_SECONDS
		if punch.Style ~= "Punch" then
			swingHeld(character, punch, time, amount)
			continue
		end
		local out = math.min(time / peak, 1)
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

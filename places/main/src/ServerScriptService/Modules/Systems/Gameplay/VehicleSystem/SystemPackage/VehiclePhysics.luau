--!strict

--[[
	How a car drives: four springs that hold the body up, and tires that push along the
	ground and resist sliding sideways. A boat floats on the same springs instead, and turns
	by its rudder. The machine that owns the car runs step() before
	every physics frame.
]]

export type Handling = {
	Mass: number,
	-- Studs per second, and studs per second squared.
	TopSpeed: number,
	ReverseSpeed: number,
	Acceleration: number,
	Braking: number,
	-- How hard the tires hold, as a share of the weight on them. For a boat, how quickly it
	-- stops sliding sideways.
	Grip: number,
	-- The most the front wheels turn, in degrees. A boat turns this many degrees a second.
	SteerAngle: number,
	Drive: "Front" | "Rear" | "All",
	-- How far the car's own weight presses the springs, in studs. More feels softer.
	Sag: number,
	IsBoat: boolean?,
}
export type Wheel = {
	-- The wheel's middle on level ground, in the chassis's space.
	Mount: Vector3,
	Radius: number,
	IsFront: boolean,
	-- Moves the wheel you see.
	Joint: Motor6D,
}
export type Car = {
	Model: Model,
	Chassis: BasePart,
	Wheels: { Wheel },
	-- The corners of a boat's waterline, in the chassis's space. Empty for a car.
	Floats: { Vector3 },
	Push: VectorForce,
	Twist: Torque,
	Handling: Handling,
}
-- Upgrade levels count from 0. Condition goes from 100 down to 0.
export type Tuning = { Engine: number, Brakes: number, Tires: number, Condition: number }
export type Input = { Throttle: number, Steer: number, IsParking: boolean }

-- How far a wheel can rise above its usual place, which is also how tall a curb it can climb.
const RISE = 1.1
const DAMPING = 0.55
-- Steering narrows to this share at top speed, so that a tap doesn't spin the car.
const FAST_STEER = 0.22
-- Slowing down with no pedal pressed, as a share of the speed each second.
const COASTING = 0.35
-- Below this speed, pressing the other way drives off instead of braking.
const TURNAROUND_SPEED = 4
-- Below this speed with no pedal pressed, the brakes hold, so a car doesn't creep downhill.
const HOLD_SPEED = 2
-- Tires push at this share of the way up to the car's middle, so turns lean it without
-- tipping it over.
const PUSH_HEIGHT = 0.75
const SIDE_STIFFNESS = 0.3
-- How quickly a car stops tumbling in the air, as a share of its spin each second.
const AIR_STEADINESS = 4
-- The sea's surface.
const WATER_Y = 0
-- A boat turns fully from this speed, and at this share of it when barely moving.
const RUDDER_SPEED, SLOW_RUDDER = 25, 0.3
const RUDDER_STRENGTH = 4
-- How far the bow rises at top speed and the inner side dips in a turn, in studs.
const BOW_RISE, BANK = 0.7, 0.6

-- What each upgrade level adds, as a share.
const ENGINE_STEP, TOP_SPEED_STEP, BRAKES_STEP, TIRES_STEP = 0.1, 0.05, 0.12, 0.06
-- A car in worse condition than this loses power, down to a share of it. It always still drives.
const WORN_CONDITION, WORN_POWER = 60, 0.45

const Module = {}

-- The names VehicleBuilder gives the parts that read() looks for.
Module.ChassisName = "Chassis"
Module.WheelAttribute = "WheelRadius"
Module.WheelJoint = "WheelJoint"
Module.PushName = "Push"
Module.TwistName = "Twist"

--[[
	What the physics needs from a car that VehicleBuilder made, or nil if it isn't one.
]]
function Module.read(model: Model, handling: Handling): Car?
	local chassis = model:FindFirstChild(Module.ChassisName)
	if not chassis or not chassis:IsA("BasePart") then
		return nil
	end
	local push = chassis:FindFirstChild(Module.PushName)
	local twist = chassis:FindFirstChild(Module.TwistName)
	if not push or not push:IsA("VectorForce") or not twist or not twist:IsA("Torque") then
		return nil
	end
	local wheels = {}
	for _, hub in model:GetChildren() do
		local radius = hub:GetAttribute(Module.WheelAttribute)
		local joint = hub:FindFirstChild(Module.WheelJoint)
		if typeof(radius) == "number" and joint and joint:IsA("Motor6D") then
			local mount = joint.C0.Position
			table.insert(wheels, {
				Mount = mount,
				Radius = radius,
				IsFront = mount.Z < 0,
				Joint = joint,
			})
		end
	end
	local floats = {}
	if handling.IsBoat then
		local half = chassis.Size * 0.4
		for _, side in { -1, 1 } do
			for _, along in { -1, 1 } do
				-- The pivot is on the waterline.
				local height = chassis.PivotOffset.Y
				table.insert(floats, Vector3.new(side * half.X, height, along * half.Z))
			end
		end
	end
	return {
		Model = model,
		Chassis = chassis,
		Wheels = wheels,
		Floats = floats,
		Push = push,
		Twist = twist,
		Handling = handling,
	}
end

-- How a car handles with its upgrades and in its condition.
function Module.tune(handling: Handling, tuning: Tuning): Handling
	local health = math.clamp(tuning.Condition / WORN_CONDITION, 0, 1)
	local power = math.lerp(WORN_POWER, 1, health)
	local tuned = table.clone(handling)
	tuned.Acceleration *= (1 + tuning.Engine * ENGINE_STEP) * power
	tuned.TopSpeed *= (1 + tuning.Engine * TOP_SPEED_STEP) * power
	tuned.Braking *= 1 + tuning.Brakes * BRAKES_STEP
	tuned.Grip *= 1 + tuning.Tires * TIRES_STEP
	return tuned
end

--[[
	The change in forward speed that the pedals ask for, in studs per second squared.
	Pressing against the direction of travel brakes.
]]
function Module.getAcceleration(handling: Handling, speed: number, throttle: number): number
	if throttle == 0 then
		return -speed * COASTING
	end
	if speed * throttle < 0 and math.abs(speed) > TURNAROUND_SPEED then
		return throttle * handling.Braking
	end
	local top = if throttle > 0 then handling.TopSpeed else handling.ReverseSpeed
	local share = math.clamp(math.abs(speed) / top, 0, 1)
	return throttle * handling.Acceleration * (1 - share * share)
end

-- The angle of the front wheels in radians, positive to the right.
function Module.getSteerAngle(handling: Handling, speed: number, steer: number): number
	local share = math.clamp(math.abs(speed) / handling.TopSpeed, 0, 1)
	return math.rad(handling.SteerAngle) * steer * math.lerp(1, FAST_STEER, math.sqrt(share))
end

--[[
	How hard one spring pushes: the mass it carries, how far the wheel is pressed up from
	its usual place, and how fast the body moves away from the ground. It looks one frame
	ahead, so the car doesn't start bouncing when the frame rate is low.
]]
function Module.getLoad(
	handling: Handling,
	mass: number,
	lift: number,
	velocity: number,
	deltaTime: number
): number
	local stiffness = mass * workspace.Gravity / handling.Sag
	local damping = 2 * DAMPING * math.sqrt(stiffness * mass)
	local resistance = damping + stiffness * deltaTime
	local push = (stiffness * lift - resistance * velocity) / (1 + resistance * deltaTime / mass)
	return math.max(mass * workspace.Gravity + push, 0)
end

-- The chassis's place without its lean, so that a car on its roof still has its sides and
-- an up that is up.
function Module.getLevelFrame(chassis: BasePart): CFrame
	local look = chassis.CFrame.LookVector * Vector3.new(1, 0, 1)
	local heading = if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis
	return CFrame.lookAlong(chassis.Position, heading)
end

function Module.createParams(car: Car): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { car.Model }
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

-- The ground under a wheel, and how far the wheel sits above its usual place.
function Module.probe(car: Car, wheel: Wheel, params: RaycastParams): (RaycastResult?, number)
	local frame, sag = car.Chassis.CFrame, car.Handling.Sag
	local origin = frame:PointToWorldSpace(wheel.Mount + Vector3.yAxis * RISE)
	local reach = RISE + sag + wheel.Radius
	local hit = workspace:Raycast(origin, -frame.UpVector * reach, params)
	local lift = if hit then RISE + wheel.Radius - hit.Distance else -sag
	return hit, lift
end

-- The change in forward speed for one frame.
local function getPull(handling: Handling, input: Input, speed: number, deltaTime: number): number
	local isHolding = input.IsParking or (input.Throttle == 0 and math.abs(speed) < HOLD_SPEED)
	return if isHolding
		then -math.sign(speed) * math.min(handling.Braking, math.abs(speed) / deltaTime)
		else Module.getAcceleration(handling, speed, input.Throttle)
end

local function stepAfloat(car: Car, input: Input, deltaTime: number): boolean
	local chassis, handling = car.Chassis, car.Handling
	local frame, mass = chassis.CFrame, chassis.AssemblyMass
	local level = Module.getLevelFrame(chassis)
	local velocity = chassis.AssemblyLinearVelocity
	local speed = velocity:Dot(level.LookVector)
	local pace = math.clamp(speed / handling.TopSpeed, 0, 1)
	local afloat = 0
	local force, torque = Vector3.zero, Vector3.zero
	for _, float in car.Floats do
		local point = frame:PointToWorldSpace(float)
		local lift = WATER_Y - point.Y
		if lift < -handling.Sag then
			continue
		end
		afloat += 1
		lift += if float.Z < 0 then BOW_RISE * pace else 0
		lift -= math.sign(float.X) * input.Steer * BANK * pace
		local sinking = chassis:GetVelocityAtPosition(point).Y
		local share = mass / #car.Floats
		local load = Vector3.yAxis
			* Module.getLoad(handling, share, math.max(lift, -handling.Sag), sinking, deltaTime)
		force += load
		torque += (point - chassis.AssemblyCenterOfMass):Cross(load)
	end
	if afloat > 0 then
		local slide = velocity:Dot(level.RightVector)
		force += level.LookVector * getPull(handling, input, speed, deltaTime) * mass
		force -= level.RightVector * slide * mass * math.min(handling.Grip * 2, 1 / deltaTime)
		local rudder = math.clamp(math.abs(speed) / RUDDER_SPEED, SLOW_RUDDER, 1)
		local turn = -input.Steer * math.rad(handling.SteerAngle) * rudder
		if speed < -1 then
			turn = -turn
		end
		local inertia = mass * (chassis.Size.X ^ 2 + chassis.Size.Z ^ 2) / 12
		local change = turn - chassis.AssemblyAngularVelocity.Y
		torque += Vector3.yAxis * change * inertia * RUDDER_STRENGTH
	end
	car.Push.Force = force
	car.Twist.Torque = torque
	return afloat == #car.Floats
end

--[[
	Pushes the car or boat for one frame. Only the machine that owns the chassis may call
	it. Returns whether all of it is down on the ground or the water.
]]
function Module.step(car: Car, input: Input, params: RaycastParams, deltaTime: number): boolean
	local chassis, handling = car.Chassis, car.Handling
	if handling.IsBoat then
		return stepAfloat(car, input, deltaTime)
	end
	local frame = chassis.CFrame
	local up = frame.UpVector
	local share = chassis.AssemblyMass / #car.Wheels
	local speed = chassis.AssemblyLinearVelocity:Dot(frame.LookVector)
	local steerAngle = Module.getSteerAngle(handling, speed, input.Steer)
	local isHolding = input.IsParking or (input.Throttle == 0 and math.abs(speed) < HOLD_SPEED)
	local acceleration = getPull(handling, input, speed, deltaTime)
	local isBraking = isHolding or acceleration * speed < 0
	local middle = chassis.AssemblyCenterOfMass
	-- A lone driver's weight sits to one side, which would pull the car that way.
	local lean = frame.RightVector * (middle - frame.Position):Dot(frame.RightVector)
	local grounded = 0

	-- Forces that last the whole frame, because one shove at its start makes the car hop
	-- when the frame rate is low.
	local force, torque = Vector3.zero, Vector3.zero
	for _, wheel in car.Wheels do
		local hit, lift = Module.probe(car, wheel, params)
		if not hit then
			continue
		end
		grounded += 1
		local velocity = chassis:GetVelocityAtPosition(hit.Position)
		local load = Module.getLoad(handling, share, lift, velocity:Dot(hit.Normal), deltaTime)

		local look = frame.LookVector
		if wheel.IsFront then
			look = CFrame.fromAxisAngle(up, -steerAngle):VectorToWorldSpace(look)
		end
		local right = look:Cross(hit.Normal)
		if right.Magnitude < 0.1 then
			continue
		end
		right = right.Unit
		local forward = hit.Normal:Cross(right)

		-- Every wheel brakes, and only the driven ones pull.
		local isDriven = handling.Drive == "All" or (handling.Drive == "Front") == wheel.IsFront
		local pull = if isBraking or handling.Drive == "All" then 1 elseif isDriven then 2 else 0
		local along = acceleration * share * pull
		local across = -velocity:Dot(right) * share * SIDE_STIFFNESS / deltaTime
		local tirePush = forward * along + right * across
		local limit = load * handling.Grip
		if tirePush.Magnitude > limit then
			tirePush = tirePush.Unit * limit
		end
		local height = (middle - hit.Position):Dot(up) * PUSH_HEIGHT
		local arm = hit.Position - middle
		force += hit.Normal * load + tirePush
		torque += arm:Cross(hit.Normal * load) + (arm + up * height + lean):Cross(tirePush)
	end
	if grounded == 0 then
		local inertia = chassis.AssemblyMass * chassis.Size.Z ^ 2 / 12
		torque = -chassis.AssemblyAngularVelocity * inertia * AIR_STEADINESS
	end
	car.Push.Force = force
	car.Twist.Torque = torque
	return grounded == #car.Wheels
end

return Module

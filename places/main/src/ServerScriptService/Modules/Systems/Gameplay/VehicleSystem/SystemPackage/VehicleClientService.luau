--!strict

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")
const ProximityPromptService = game:GetService("ProximityPromptService")
const RunService = game:GetService("RunService")

const VehiclePhysics = require("./VehiclePhysics")

type Vehicle = {
	Car: VehiclePhysics.Car,
	Params: RaycastParams,
	Spin: number,
	Steer: number,
}

const TAG = "Vehicle"
const ID_ATTRIBUTE = "VehicleId"
-- Wheels farther from the camera than this stay still.
const WHEEL_VIEW_DISTANCE = 260
const WAKE_SPEED = 6
const STEER_SPEED = 4.5 -- full turns of the wheel per second
const FLIPPED_UP, FLIPPED_SECONDS, FLIPPED_SPEED = 0.3, 2, 12

local Module = {}

local getHandling = nil :: ((id: string, model: Model) -> VehiclePhysics.Handling?)?
local vehicles = {} :: { [Model]: Vehicle }
local driven = nil :: Vehicle?
local flippedFor = 0

--[[
	Sets how each car handles. It is asked again when the car's attributes change. Call it
	once, from a setup's Init.
]]
function Module:Configure(newGetHandling: (id: string, model: Model) -> VehiclePhysics.Handling?)
	getHandling = newGetHandling
end

-- The car this player drives, or nil on foot.
function Module:GetModel(): Model?
	return driven and driven.Car.Model
end

-- The speed along the road of the car this player drives, in studs per second, or nil on foot.
function Module:GetSpeed(): number?
	if not driven then
		return nil
	end
	local chassis = driven.Car.Chassis
	return math.abs(chassis.AssemblyLinearVelocity:Dot(chassis.CFrame.LookVector))
end

local function addVehicle(model: Instance)
	local id = model:GetAttribute(ID_ATTRIBUTE)
	if not model:IsA("Model") or typeof(id) ~= "string" or not getHandling then
		return
	end
	const READ = getHandling
	local handling = READ(id, model)
	local car = handling and VehiclePhysics.read(model, handling)
	if not car then
		return
	end
	model.AttributeChanged:Connect(function()
		car.Handling = READ(id, model) or car.Handling
	end)
	vehicles[model] = {
		Car = car,
		Params = VehiclePhysics.createParams(car),
		Spin = 0,
		Steer = 0,
	}
end

-- Other players' steering isn't sent, so their front wheels follow how the car turns.
local function guessSteer(car: VehiclePhysics.Car, speed: number): number
	if math.abs(speed) < 3 then
		return 0
	end
	local turn = -car.Chassis.AssemblyAngularVelocity:Dot(car.Chassis.CFrame.UpVector)
	local wheelbase = 0
	for _, wheel in car.Wheels do
		wheelbase = math.max(wheelbase, math.abs(wheel.Mount.Z) * 2)
	end
	return math.clamp(math.atan(turn * wheelbase / speed), -0.6, 0.6)
end

local function showWake(chassis: BasePart, speed: number)
	for _, emitter in chassis:GetDescendants() do
		if emitter:IsA("ParticleEmitter") then
			emitter.Enabled = math.abs(speed) > WAKE_SPEED
			emitter.Rate = math.clamp(math.abs(speed), 0, 60)
		end
	end
end

local function turnWheels(vehicle: Vehicle, deltaTime: number)
	local car = vehicle.Car
	local chassis = car.Chassis
	local speed = chassis.AssemblyLinearVelocity:Dot(chassis.CFrame.LookVector)
	if #car.Floats > 0 then
		showWake(chassis, speed)
		return
	end
	local steer = if vehicle == driven
		then VehiclePhysics.getSteerAngle(car.Handling, speed, vehicle.Steer)
		else guessSteer(car, speed)
	vehicle.Spin = (vehicle.Spin + speed * deltaTime / car.Wheels[1].Radius) % (2 * math.pi)
	for _, wheel in car.Wheels do
		local _, lift = VehiclePhysics.probe(car, wheel, vehicle.Params)
		wheel.Joint.Transform = CFrame.new(0, lift, 0)
			* CFrame.Angles(0, if wheel.IsFront then -steer else 0, 0)
			* CFrame.Angles(-vehicle.Spin, 0, 0)
	end
end

local function findDriven(): (Vehicle?, VehicleSeat?)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and seat:IsA("VehicleSeat") and seat.Parent then
		return vehicles[seat.Parent :: Model], seat
	end
	return nil, nil
end

-- A car on its roof can't be driven off it, so it turns back over after a moment.
local function turnBackOver(car: VehiclePhysics.Car, deltaTime: number)
	local chassis = car.Chassis
	local isFlipped = chassis.CFrame.UpVector.Y < FLIPPED_UP
		and chassis.AssemblyLinearVelocity.Magnitude < FLIPPED_SPEED
	flippedFor = if isFlipped then flippedFor + deltaTime else 0
	if flippedFor < FLIPPED_SECONDS then
		return
	end
	flippedFor = 0
	chassis.CFrame = VehiclePhysics.getLevelFrame(chassis) + Vector3.yAxis * 4
	chassis.AssemblyLinearVelocity = Vector3.zero
	chassis.AssemblyAngularVelocity = Vector3.zero
end

local function update(deltaTime: number)
	local vehicle, seat = findDriven()
	driven = vehicle
	if vehicle and seat and not vehicle.Car.Chassis.Anchored then
		local change = STEER_SPEED * deltaTime
		vehicle.Steer += math.clamp(seat.SteerFloat - vehicle.Steer, -change, change)
		local input = { Throttle = seat.ThrottleFloat, Steer = vehicle.Steer, IsParking = false }
		VehiclePhysics.step(vehicle.Car, input, vehicle.Params, deltaTime)
		turnBackOver(vehicle.Car, deltaTime)
	end
	local camera = workspace.CurrentCamera
	for _, shown in vehicles do
		local chassis = shown.Car.Chassis
		local isNear = camera
			and (camera.CFrame.Position - chassis.Position).Magnitude < WHEEL_VIEW_DISTANCE
		if isNear and not chassis.Anchored then
			turnWheels(shown, deltaTime)
		elseif #shown.Car.Floats > 0 then
			showWake(chassis, 0)
		end
	end
end

local function hidePromptsWhileSeated(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.Seated:Connect(function(isSeated, seat)
		ProximityPromptService.Enabled = not (isSeated and seat and vehicles[seat.Parent :: Model])
	end)
	ProximityPromptService.Enabled = true
end

function Module:Start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(addVehicle)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(model)
		vehicles[model :: Model] = nil
	end)
	for _, model in CollectionService:GetTagged(TAG) do
		addVehicle(model)
	end
	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(hidePromptsWhileSeated)
	if player.Character then
		task.spawn(hidePromptsWhileSeated, player.Character)
	end
	RunService.PreSimulation:Connect(update)
end

return Module

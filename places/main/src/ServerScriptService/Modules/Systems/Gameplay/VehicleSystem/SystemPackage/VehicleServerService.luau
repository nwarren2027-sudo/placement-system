--!strict

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")
const RunService = game:GetService("RunService")

const VehicleBuilder = require("./VehicleBuilder")
const VehicleLook = require("./VehicleLook")
const VehiclePhysics = require("./VehiclePhysics")

export type Config = {
	GetDefinition: (id: string) -> VehicleBuilder.Definition?,
	-- The model of a car to build from.
	GetTemplate: (id: string) -> Model?,
	-- The car whose wheels those without their own wear.
	DefaultWheels: string,
}
type Vehicle = {
	Car: VehiclePhysics.Car,
	Params: RaycastParams,
	DriverSeat: VehicleSeat,
	Seats: { Seat },
	-- When an unattended car started rolling to a stop.
	RollingSince: number,
	-- From a driver who isn't a player.
	Input: VehiclePhysics.Input?,
}

const TAG = "Vehicle"
const ID_ATTRIBUTE = "VehicleId"
const STOPPED_SPEED = 1.5
const MAX_ROLL_SECONDS = 8
-- Long enough that the driver's own device sees them seated before the car moves.
const SIT_SECONDS = 0.25
const BODY_SIZE = Vector3.new(2, 4, 2)
const DOOR_GAP = 2.2
-- How far from a boat's side to look for a dock to step onto, and how high it can be.
const DOCK_REACH = 9
const DOCK_HEIGHT = 9
-- Characters are larger than the cars are made for, so riders shrink to fit under the roof.
-- shortcut: one size for everyone, so a tall hat can still poke out; measure it if it matters.
const RIDER_SCALE = 0.7
const PARKING = { Throttle = 0, Steer = 0, IsParking = true }

local Module = {}

local config = nil :: Config?
local vehicles = {} :: { [Model]: Vehicle }

--[[
	Sets where cars come from. Call it once, from a setup's Init.
]]
function Module:Configure(newConfig: Config)
	config = newConfig
end

local function getOccupant(seat: Seat): Player?
	local humanoid = seat.Occupant
	return if humanoid then Players:GetPlayerFromCharacter(humanoid.Parent) else nil
end

-- The closest dry place beside a boat to stand on, or nil out at sea.
local function findDock(
	vehicle: Vehicle,
	frame: CFrame,
	place: Vector3,
	overlap: OverlapParams
): Vector3?
	local chassis = vehicle.Car.Chassis
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = overlap.FilterDescendantsInstances
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local best, bestDistance = nil :: Vector3?, math.huge
	for _, side in { -1, 1 } do
		for _, along in { place.Z, -chassis.Size.Z / 3, 0, chassis.Size.Z / 3 } do
			for gap = 1.5, DOCK_REACH, 1.5 do
				local spot = Vector3.new(side * (chassis.Size.X / 2 + gap), 0, along)
				local above = frame:PointToWorldSpace(spot) * Vector3.new(1, 0, 1)
					+ Vector3.yAxis * DOCK_HEIGHT
				-- Nothing lower than a stud above the water counts as dry.
				local hit = workspace:Raycast(above, -Vector3.yAxis * (DOCK_HEIGHT - 1), params)
				local distance = (spot - place).Magnitude
				if not hit or hit.Normal.Y < 0.7 or distance >= bestDistance then
					continue
				end
				local stand = hit.Position + Vector3.yAxis * 3.1
				if #workspace:GetPartBoundsInBox(CFrame.new(stand), BODY_SIZE, overlap) == 0 then
					best, bestDistance = stand, distance
				end
			end
		end
	end
	return best
end

-- Puts a player who got out beside the car, on the first side with room.
local function placeBeside(vehicle: Vehicle, seat: BasePart, character: Model)
	local chassis = vehicle.Car.Chassis
	local frame = VehiclePhysics.getLevelFrame(chassis)
	local place = frame:PointToObjectSpace(seat.Position)
	local reach = chassis.Size.X / 2 + DOOR_GAP
	local near = if place.X < 0 then -1 else 1
	local params = OverlapParams.new()
	params.FilterDescendantsInstances = { vehicle.Car.Model, character }
	params.RespectCanCollide = true
	local dock = if #vehicle.Car.Floats > 0 then findDock(vehicle, frame, place, params) else nil
	if dock then
		character:PivotTo(CFrame.new(dock) * frame.Rotation)
		return
	end
	local spots = {
		Vector3.new(near * reach, 2.5, place.Z),
		Vector3.new(-near * reach, 2.5, place.Z),
		Vector3.new(0, 2.5, chassis.Size.Z / 2 + DOOR_GAP),
		Vector3.new(0, 7, 0),
	}
	for index, spot in spots do
		local position = frame:PointToWorldSpace(spot)
		local isFree = #workspace:GetPartBoundsInBox(CFrame.new(position), BODY_SIZE, params) == 0
		if isFree or index == #spots then
			character:PivotTo(CFrame.new(position) * frame.Rotation)
			return
		end
	end
end

-- Lets a car go once its driver is in place. Any sooner and the seat would pull the car to
-- the driver, instead of the driver to the car.
local function letGoAsync(vehicle: Vehicle, driver: Player)
	task.wait(SIT_SECONDS)
	local chassis = vehicle.Car.Chassis
	if chassis:IsDescendantOf(workspace) and getOccupant(vehicle.DriverSeat :: any) == driver then
		chassis.Anchored = false
		chassis:SetNetworkOwner(driver)
	end
end

local function observeSeat(vehicle: Vehicle, seat: Seat)
	local lastHumanoid = nil :: Humanoid?
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local chassis = vehicle.Car.Chassis
		local humanoid = seat.Occupant
		local left = lastHumanoid
		lastHumanoid = humanoid
		if seat :: Instance == vehicle.DriverSeat then
			local driver = getOccupant(seat)
			if driver then
				task.spawn(letGoAsync, vehicle, driver)
			elseif not chassis.Anchored then
				chassis:SetNetworkOwner(nil)
				vehicle.RollingSince = os.clock()
			end
		end
		if humanoid and humanoid ~= left then
			(humanoid.Parent :: Model):ScaleTo(RIDER_SCALE)
		end
		if left and left ~= humanoid and left.Health > 0 and left.Parent then
			(left.Parent :: Model):ScaleTo(1)
			placeBeside(vehicle, seat, left.Parent :: Model)
		end
	end)
end

--[[
	Makes a car, parked at a place on the ground with its front toward the frame's look
	direction. Returns nil when there is no such car. wheelsFrom is the car whose wheels to
	put on it.
]]
function Module:Spawn(
	id: string,
	frame: CFrame,
	look: VehicleLook.Look?,
	wheelsFrom: string?
): Model?
	if not config then
		error("VehicleServerService:Configure must be called first")
	end
	local definition = config.GetDefinition(id)
	local template = config.GetTemplate(id)
	local wheelSource = config.GetTemplate(wheelsFrom or config.DefaultWheels)
	if not definition or not template or not wheelSource then
		warn(`[Vehicle] There is no model for {id}`)
		return nil
	end
	local model = VehicleBuilder.build(definition, template, wheelSource, look or {})
	local car = VehiclePhysics.read(model, definition.Handling)
	if not car then
		error(`{id} was built without a chassis`)
	end
	local vehicle = {
		Car = car,
		Params = VehiclePhysics.createParams(car),
		DriverSeat = model:FindFirstChildWhichIsA("VehicleSeat") :: VehicleSeat,
		Seats = {},
		RollingSince = 0,
	} :: Vehicle
	for index = 1, #definition.Seats do
		local seat = model:FindFirstChild(`Seat{index}`) :: Seat
		table.insert(vehicle.Seats, seat)
		observeSeat(vehicle, seat)
	end
	vehicles[model] = vehicle
	model.Destroying:Once(function()
		vehicles[model] = nil
	end)
	model:SetAttribute(ID_ATTRIBUTE, id)
	CollectionService:AddTag(model, TAG)
	model:PivotTo(frame)
	model.Parent = workspace
	return model
end

local function sit(character: Model?, model: Model, firstSeat: number): boolean
	local vehicle = vehicles[model]
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not vehicle or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		return false
	end
	for index = firstSeat, #vehicle.Seats do
		if not vehicle.Seats[index].Occupant then
			vehicle.Seats[index]:Sit(humanoid)
			return true
		end
	end
	return false
end

--[[
	Seats the player at the wheel, or in the next free seat. Returns whether there was
	room.
]]
function Module:Enter(player: Player, model: Model): boolean
	return sit(player.Character, model, 1)
end

-- Seats the player in a free seat other than the driver's.
function Module:EnterAsPassenger(player: Player, model: Model): boolean
	return sit(player.Character, model, 2)
end

-- Seats someone who isn't a player in a free seat other than the driver's.
function Module:SeatPassenger(character: Model, model: Model): boolean
	return sit(character, model, 2)
end

-- Seats someone who isn't a player at the wheel. Drive() moves the car for them.
function Module:SeatDriver(character: Model, model: Model): boolean
	return sit(character, model, 1)
end

--[[
	Holds these pedals and this steering until the next call, for a driver who isn't a
	player. nil lets go, and the car stops by itself once its driver is out.
]]
function Module:Drive(model: Model, input: VehiclePhysics.Input?)
	local vehicle = vehicles[model]
	if not vehicle then
		return
	end
	local chassis = vehicle.Car.Chassis
	if input and not vehicle.Input then
		chassis.Anchored = false
		chassis:SetNetworkOwner(nil)
	elseif vehicle.Input and not input then
		vehicle.RollingSince = os.clock()
	end
	vehicle.Input = input
end

function Module:GetDriver(model: Model): Player?
	local vehicle = vehicles[model]
	return if vehicle then getOccupant(vehicle.DriverSeat :: any) else nil
end

function Module:IsOccupied(model: Model): boolean
	local vehicle = vehicles[model]
	if vehicle then
		for _, seat in vehicle.Seats do
			if seat.Occupant then
				return true
			end
		end
	end
	return false
end

-- Lets everyone out, and parks the car at a place on the ground.
function Module:Park(model: Model, frame: CFrame)
	local vehicle = vehicles[model]
	if not vehicle then
		return
	end
	for _, seat in vehicle.Seats do
		if seat.Occupant then
			seat.Occupant.Sit = false
		end
	end
	local chassis = vehicle.Car.Chassis
	chassis.AssemblyLinearVelocity = Vector3.zero
	chassis.AssemblyAngularVelocity = Vector3.zero
	chassis.Anchored = true
	model:PivotTo(frame)
end

-- Lets everyone out beside the car, and takes it away.
function Module:Remove(model: Model)
	local vehicle = vehicles[model]
	if not vehicle then
		return
	end
	local riders = {} :: { { Character: Model, Seat: Seat } }
	for _, seat in vehicle.Seats do
		if seat.Occupant then
			seat.Occupant.Sit = false
			table.insert(riders, { Character = seat.Occupant.Parent :: Model, Seat = seat })
		end
	end
	model:Destroy()
	for _, rider in riders do
		if rider.Character.Parent then
			rider.Character:ScaleTo(1)
			placeBeside(vehicle, rider.Seat, rider.Character)
		end
	end
end

-- Moves cars whose drivers aren't players, and brakes those that nobody drives until they
-- stop, where it fixes them in place.
local function stepCars(deltaTime: number)
	for _, vehicle in vehicles do
		local chassis = vehicle.Car.Chassis
		if vehicle.Input then
			VehiclePhysics.step(vehicle.Car, vehicle.Input, vehicle.Params, deltaTime)
			continue
		elseif chassis.Anchored or vehicle.DriverSeat.Occupant then
			continue
		end
		local isDown = VehiclePhysics.step(vehicle.Car, PARKING, vehicle.Params, deltaTime)
		local isStopped = isDown and chassis.AssemblyLinearVelocity.Magnitude < STOPPED_SPEED
		local seconds = os.clock() - vehicle.RollingSince
		if (isStopped and seconds > 0.5) or seconds > MAX_ROLL_SECONDS then
			chassis.Anchored = true
		end
	end
end

function Module:Start()
	RunService.PreSimulation:Connect(stepCars)
end

return Module

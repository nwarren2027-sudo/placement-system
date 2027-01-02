--!strict

--[[
	Turns a model of a car into one that drives: an unseen chassis that collides, seats,
	and wheels that can turn. The model's pivot is on the ground and its front faces -Z.
]]

const VehiclePhysics = require("./VehiclePhysics")

export type Definition = {
	Name: string,
	Handling: VehiclePhysics.Handling,
	-- The driver's seat first, from the pivot.
	Seats: { Vector3 },
	-- How high the body's floor and the bottom of its windows are.
	FloorHeight: number,
	WindowHeight: number,
	-- Where the roof starts and ends, along Z.
	Cabin: NumberRange,
	-- For models whose wheels are part of the body: where to put turning ones over them.
	WheelSpots: { FrontZ: number, RearZ: number, Side: number, Radius: number }?,
}

const WHEEL_REACH = 1.6
const DISC_COLOR = Color3.fromRGB(24, 24, 26)

local Module = {}

local function createHidden(className: string, name: string, size: Vector3, parent: Instance): any
	local part = Instance.new(className) :: any
	part.Name = name
	part.Size = size
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Parent = parent
	return part
end

local function weld(part: BasePart, to: BasePart)
	local joint = Instance.new("WeldConstraint")
	joint.Part0 = to
	joint.Part1 = part
	joint.Parent = part
end

local function isWheelPart(part: BasePart): boolean
	return part.Name == "tire" or string.find(part.Name, "_wheel") ~= nil
end

-- Springs, door linings, and other parts that can't be seen from outside.
local function isUnseen(part: BasePart): boolean
	return not part:IsA("MeshPart")
		or part.Transparency >= 1
		or string.find(part.Name, "_int$") ~= nil
end

-- The size of a model centered on its pivot, which sits on the ground. GetExtentsSize
-- counts the empty corners of turned parts.
local function measure(model: Model): Vector3
	local pivot = model:GetPivot()
	local reach = Vector3.zero
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local place, half = pivot:ToObjectSpace(part.CFrame), part.Size / 2
			local spread = place.RightVector:Abs() * half.X
				+ place.UpVector:Abs() * half.Y
				+ place.LookVector:Abs() * half.Z
			reach = reach:Max(place.Position:Abs() + spread)
		end
	end
	return reach * Vector3.new(2, 1, 2)
end

-- Copies the corner wheels of another model onto a body whose own wheels can't turn.
local function addWheels(
	model: Model,
	from: Model,
	spots: { FrontZ: number, RearZ: number, Side: number, Radius: number }
)
	local pivot, fromPivot = model:GetPivot(), from:GetPivot()
	for _, source in from:GetDescendants() do
		if not source:IsA("MeshPart") or not isWheelPart(source) then
			continue
		end
		local place = fromPivot:ToObjectSpace(source.CFrame)
		for _, tire in from:GetDescendants() do
			if not tire:IsA("BasePart") or tire.Name ~= "tire" then
				continue
			end
			local tirePlace = fromPivot:PointToObjectSpace(tire.Position)
			if (tirePlace - place.Position).Magnitude > WHEEL_REACH then
				continue
			end
			local scale = spots.Radius * 2 / tire.Size.Y
			local spot = Vector3.new(
				math.sign(tirePlace.X) * spots.Side,
				spots.Radius,
				if tirePlace.Z < 0 then spots.FrontZ else spots.RearZ
			)
			local copy = source:Clone()
			copy.Size *= scale
			copy.CFrame = pivot * (place.Rotation + spot + (place.Position - tirePlace) * scale)
			copy.Parent = model
		end
	end
end

-- A dark disc behind a borrowed wheel's spokes, which hides the body's own wheel.
local function addDisc(model: Model, hub: BasePart, side: number, radius: number)
	local disc = createHidden("Part", "Disc", Vector3.new(0.1, radius * 1.45, radius * 1.45), model)
	disc.Shape = Enum.PartType.Cylinder
	disc.Color = DISC_COLOR
	disc.Transparency = 0
	disc.CFrame = hub.CFrame * CFrame.new(side * radius * 0.21, 0, 0)
	weld(disc, hub)
end

local function rigWheels(model: Model, chassis: BasePart, isBorrowed: boolean)
	local pivot = model:GetPivot()
	local wheelParts, tires = {}, {}
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") and isWheelPart(part) then
			table.insert(wheelParts, part)
			if part.Name == "tire" then
				table.insert(tires, part)
			end
		end
	end
	for _, tire in tires do
		local place = pivot:PointToObjectSpace(tire.Position)
		local name =
			`{if place.Z < 0 then "Front" else "Rear"}{if place.X < 0 then "Left" else "Right"}`
		local hub = createHidden("Part", name, Vector3.one * 0.4, model)
		hub.CFrame = pivot.Rotation + tire.Position
		hub:SetAttribute(VehiclePhysics.WheelAttribute, tire.Size.Y / 2)
		local joint = Instance.new("Motor6D")
		joint.Name = VehiclePhysics.WheelJoint
		joint.Part0 = chassis
		joint.Part1 = hub
		joint.C0 = chassis.CFrame:ToObjectSpace(hub.CFrame)
		joint.Parent = hub
		if isBorrowed then
			addDisc(model, hub, math.sign(place.X), tire.Size.Y / 2)
		end
		for _, part in wheelParts do
			if (part.Position - tire.Position).Magnitude <= WHEEL_REACH then
				weld(part, hub)
			end
		end
	end
end

--[[
	Builds a car at the template's own position. Its chassis is anchored: whoever spawns
	it lets go once someone drives.
]]
function Module.build(definition: Definition, template: Model, wheelSource: Model): Model
	local pivot = template:GetPivot()
	local model = Instance.new("Model")
	model.Name = definition.Name
	model.WorldPivot = pivot
	-- Only what can be seen: the templates also hold springs, empty folders, and the like.
	for _, part in template:GetDescendants() do
		if part:IsA("BasePart") and not isUnseen(part) then
			part:Clone().Parent = model
		end
	end
	local size = measure(model)
	if definition.WheelSpots then
		addWheels(model, wheelSource, definition.WheelSpots)
	end

	local bodyHeight = definition.WindowHeight - definition.FloorHeight
	-- The mirrors stick out past the body.
	local bodySize = Vector3.new(size.X - 0.6, bodyHeight, size.Z - 0.4)
	local chassis = createHidden("Part", VehiclePhysics.ChassisName, bodySize, model)
	local middle = (definition.FloorHeight + definition.WindowHeight) / 2
	chassis.CFrame = pivot * CFrame.new(0, middle, 0)
	chassis.PivotOffset = CFrame.new(0, -middle, 0)
	chassis.CanCollide = true
	chassis.CanQuery = true
	chassis.Massless = false
	-- Slick, so that a car slides along a wall it scrapes instead of sticking to it.
	chassis.CustomPhysicalProperties = PhysicalProperties.new(
		definition.Handling.Mass / (bodySize.X * bodySize.Y * bodySize.Z),
		0.15,
		0.1,
		100,
		1
	)

	local push = Instance.new("VectorForce")
	push.Name = VehiclePhysics.PushName
	push.RelativeTo = Enum.ActuatorRelativeTo.World
	push.ApplyAtCenterOfMass = true
	push.Force = Vector3.zero
	local twist = Instance.new("Torque")
	twist.Name = VehiclePhysics.TwistName
	twist.RelativeTo = Enum.ActuatorRelativeTo.World
	twist.Torque = Vector3.zero
	local attachment = Instance.new("Attachment")
	attachment.Parent = chassis
	push.Attachment0, twist.Attachment0 = attachment, attachment
	push.Parent, twist.Parent = chassis, chassis

	rigWheels(model, chassis, definition.WheelSpots ~= nil)
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") then
			if not isWheelPart(part) then
				weld(part, chassis)
			end
			part.Anchored = false
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Massless = true
		end
	end

	local cabinLength = definition.Cabin.Max - definition.Cabin.Min
	local cabinSize = Vector3.new(size.X - 2, size.Y - definition.WindowHeight, cabinLength)
	local cabin = createHidden("Part", "Cabin", cabinSize, model)
	cabin.CFrame = pivot
		* CFrame.new(
			0,
			(definition.WindowHeight + size.Y) / 2,
			(definition.Cabin.Min + definition.Cabin.Max) / 2
		)
	cabin.CanCollide = true
	cabin.CanQuery = true
	cabin.CustomPhysicalProperties = chassis.CustomPhysicalProperties
	weld(cabin, chassis)

	for index, position in definition.Seats do
		local className = if index == 1 then "VehicleSeat" else "Seat"
		local seat = createHidden(className, `Seat{index}`, Vector3.new(1.6, 0.4, 1.6), model)
		seat.CFrame = pivot * CFrame.new(position)
		if index == 1 then
			seat.HeadsUpDisplay = false
		end
		weld(seat, chassis)
	end

	model.PrimaryPart = chassis
	-- A car with half its parts streamed in would drive on missing wheels.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	chassis.Anchored = true
	return model
end

return Module

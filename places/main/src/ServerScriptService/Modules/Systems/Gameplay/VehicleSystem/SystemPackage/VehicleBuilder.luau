--!strict

--[[
	Turns a model of a car into one that drives: an unseen chassis that collides, seats,
	and wheels that can turn. The model's pivot is on the ground and its front faces -Z.
]]

const VehicleLook = require("./VehicleLook")
const VehiclePhysics = require("./VehiclePhysics")

export type Definition = {
	Name: string,
	Handling: VehiclePhysics.Handling,
	-- The driver's seat first, from the pivot.
	Seats: { Vector3 },
	-- How high the body's floor and the bottom of its windows are.
	FloorHeight: number,
	WindowHeight: number,
	-- Where the roof starts and ends, along Z. Open boats have none.
	Cabin: NumberRange?,
	-- A boat's width, height above the water, and length. Its pivot is on the waterline.
	Hull: Vector3?,
	-- For models whose wheels are part of the body: where to put turning ones over them.
	WheelSpots: VehicleLook.WheelSpots?,
}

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

-- What can be seen of a template, as opposed to the hidden parts this module adds.
local function isBody(part: Instance): boolean
	return part:IsA("MeshPart") or part:IsA("UnionOperation")
end

local function weld(part: BasePart, to: BasePart)
	local joint = Instance.new("WeldConstraint")
	joint.Part0 = to
	joint.Part1 = part
	joint.Parent = part
end

-- Springs, door linings, and other parts that can't be seen from outside.
local function isUnseen(part: BasePart): boolean
	return not isBody(part) or part.Transparency >= 1 or string.find(part.Name, "_int$") ~= nil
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

-- Light strips along both sides, and their glow on the road.
local function addGlow(model: Model, chassis: BasePart, color: Color3)
	for _, side in { -1, 1 } do
		local size = Vector3.new(0.15, 0.15, chassis.Size.Z * 0.38)
		local strip = createHidden("Part", "GlowStrip", size, model)
		strip.Color = color
		strip.Material = Enum.Material.Neon
		strip.Transparency = 0
		strip.CFrame = chassis.CFrame
			* CFrame.new(side * (chassis.Size.X / 2 - 0.5), -chassis.Size.Y / 2, 0)
		weld(strip, chassis)
	end
	local attachment = Instance.new("Attachment")
	attachment.Position = Vector3.yAxis * (-chassis.Size.Y / 2 - 0.4)
	attachment.Parent = chassis
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = 3
	light.Range = 13
	light.Parent = attachment
end

-- Foam behind the stern, which the client turns on with speed.
local function addWake(chassis: BasePart)
	local waterline = chassis.PivotOffset.Y + 0.3
	for _, side in { -1, 1 } do
		local attachment = Instance.new("Attachment")
		attachment.Position =
			Vector3.new(side * chassis.Size.X * 0.3, waterline, chassis.Size.Z * 0.48)
		attachment.Parent = chassis
		local foam = Instance.new("ParticleEmitter")
		foam.Enabled = false
		foam.Texture = "rbxasset://textures/particles/smoke_main.dds"
		foam.Color = ColorSequence.new(Color3.new(1, 1, 1))
		foam.LightInfluence = 1
		foam.Lifetime = NumberRange.new(1, 1.8)
		foam.Size = NumberSequence.new(chassis.Size.X * 0.35, chassis.Size.X * 0.7)
		foam.Rate = 45
		foam.Transparency = NumberSequence.new(0.6, 1)
		foam.Speed = NumberRange.new(1, 3)
		foam.SpreadAngle = Vector2.new(40, 40)
		foam.Rotation = NumberRange.new(0, 360)
		foam.Parent = attachment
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
		if part:IsA("MeshPart") and VehicleLook.isWheelPart(part) then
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
			if (part.Position - tire.Position).Magnitude <= VehicleLook.WheelReach then
				weld(part, hub)
			end
		end
	end
end

-- The solid part above the windows' sills.
local function addCabin(
	model: Model,
	chassis: BasePart,
	size: Vector3,
	windowHeight: number,
	roof: NumberRange
)
	local cabinLength = roof.Max - roof.Min
	local cabinSize = Vector3.new(size.X - 2, size.Y - windowHeight, cabinLength)
	local cabin = createHidden("Part", "Cabin", cabinSize, model)
	cabin.CFrame = model:GetPivot()
		* CFrame.new(0, (windowHeight + size.Y) / 2, (roof.Min + roof.Max) / 2)
	cabin.CanCollide = true
	cabin.CanQuery = true
	cabin.CustomPhysicalProperties = chassis.CustomPhysicalProperties
	weld(cabin, chassis)
end

--[[
	Builds a car at the template's own position. Its chassis is anchored: whoever spawns
	it lets go once someone drives.
]]
function Module.build(
	definition: Definition,
	template: Model,
	wheelSource: Model,
	look: VehicleLook.Look
): Model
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
	local size = definition.Hull or measure(model)
	VehicleLook.dress(model, definition.WheelSpots, look, wheelSource)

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

	if definition.Hull then
		addWake(chassis)
	else
		rigWheels(model, chassis, definition.WheelSpots ~= nil)
	end
	if look.Glow then
		addGlow(model, chassis, look.Glow)
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and isBody(part) then
			if not VehicleLook.isWheelPart(part) then
				weld(part, chassis)
			end
			part.Anchored = false
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Massless = true
		end
	end

	if definition.Cabin then
		addCabin(model, chassis, size, definition.WindowHeight, definition.Cabin)
	end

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

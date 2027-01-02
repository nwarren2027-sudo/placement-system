--!strict

--[[
	How a car looks: its paint, wheels, and rims. Works on the real car and on a copy a
	screen shows. The model's pivot is on the ground and its front faces -Z.
]]

export type Look = {
	Paint: Color3?,
	-- Puts on the wheels of the wheel source in place of the car's own.
	HasNewWheels: boolean?,
	RimColor: Color3?,
	Glow: Color3?,
}
-- Where a car's four wheels go, from the pivot.
export type WheelSpots = { FrontZ: number, RearZ: number, Side: number, Radius: number }

const WHEEL_REACH = 1.6
-- Smaller rims must stand out this much more to cover the ones that are part of a body.
const COVER_GAP = 0.2
const PANEL_NAMES = {
	body = true,
	bumper = true,
	hood = true,
	rear_bumper = true,
	roof = true,
	trrunk = true,
} :: { [string]: boolean? }
const PANEL_ENDINGS = { "_door$", "_fender$", "_mirror_frame$" }

local Module = {}

Module.WheelReach = WHEEL_REACH

function Module.isWheelPart(part: BasePart): boolean
	return part.Name == "tire" or string.find(part.Name, "_wheel") ~= nil
end

local function isPanel(part: BasePart): boolean
	if PANEL_NAMES[part.Name] then
		return true
	end
	for _, ending in PANEL_ENDINGS do
		if string.find(part.Name, ending) then
			return true
		end
	end
	return false
end

-- Takes off the car's own wheels, and returns where they were.
local function takeWheels(model: Model): WheelSpots?
	local pivot = model:GetPivot()
	local spots = { FrontZ = 0, RearZ = 0, Side = 0, Radius = 0 }
	local tires = 0
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") or not Module.isWheelPart(part) then
			continue
		end
		if part.Name == "tire" then
			local place = pivot:PointToObjectSpace(part.Position)
			tires += 1
			spots.Side = math.max(spots.Side, math.abs(place.X))
			spots.Radius = math.max(spots.Radius, part.Size.Y / 2)
			if place.Z < 0 then
				spots.FrontZ = place.Z
			else
				spots.RearZ = place.Z
			end
		end
		part:Destroy()
	end
	return if tires > 0 then spots else nil
end

local function addWheels(model: Model, from: Model, spots: WheelSpots, gap: number)
	local pivot, fromPivot = model:GetPivot(), from:GetPivot()
	for _, source in from:GetDescendants() do
		if not source:IsA("MeshPart") or not Module.isWheelPart(source) then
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
				math.sign(tirePlace.X) * (spots.Side + gap),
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

--[[
	Gives a car its look. wheelSpots is for models whose own wheels are part of the body,
	which always wear the wheel source's wheels and can't be painted.
]]
function Module.dress(model: Model, wheelSpots: WheelSpots?, look: Look, wheelSource: Model)
	if wheelSpots or look.HasNewWheels then
		local spots = wheelSpots or takeWheels(model)
		if spots then
			local gap = if wheelSpots and look.HasNewWheels then COVER_GAP else 0
			addWheels(model, wheelSource, spots, gap)
		end
	end
	for _, part in model:GetDescendants() do
		if not part:IsA("MeshPart") then
			continue
		end
		if look.Paint and not wheelSpots and isPanel(part) then
			part.Color = look.Paint
		elseif look.RimColor and string.find(part.Name, "_wheel_trim$") then
			part.Color = look.RimColor
		end
	end
end

return Module

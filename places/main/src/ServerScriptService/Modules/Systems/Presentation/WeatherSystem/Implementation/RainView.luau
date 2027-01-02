--!strict

--[[
	Rain around the camera. It falls in square cells, and each cell looks for the highest
	thing under it, so that the drops end on a roof and never fall indoors.
]]

const UserInputService = game:GetService("UserInputService")

const CELL_SIZE = 11
const CELLS, TOUCH_CELLS = 6, 4
-- From the camera up to where drops appear, and how high a roof can be above it.
const HEIGHT, LOOK_UP = 24, 260
const FALL_SPEED = 75
-- Drops per second in a cell, in the heaviest rain.
const RATE = 60
const SPLASHES, SPLASH_SECONDS = 10, 0.05
const LOOK_SECONDS = 0.15
const DROP_COLOR = ColorSequence.new(Color3.fromRGB(196, 212, 228))
const TEXTURE = "rbxasset://textures/particles/smoke_main.dds"

type Cell = { Part: BasePart, Emitter: ParticleEmitter }
type Splash = { Attachment: Attachment, Emitter: ParticleEmitter }

local Module = {}

local folder = nil :: Folder?
local cells = {} :: { Cell }
local splashes = {} :: { Splash }
local columns = 0
local strength = 0
local nextSplash = 1
local random = Random.new()
local params = RaycastParams.new()
params.IgnoreWater = false

local function createPart(size: Vector3): BasePart
	local part = Instance.new("Part")
	part.Anchored, part.Transparency, part.Size = true, 1, size
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	part.CastShadow = false
	part.Parent = folder
	return part
end

local function build()
	local newFolder = Instance.new("Folder")
	newFolder.Name = "Rain"
	folder = newFolder
	local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	columns = if isTouch then TOUCH_CELLS else CELLS
	for _ = 1, columns ^ 2 do
		local part = createPart(Vector3.new(CELL_SIZE, 0.2, CELL_SIZE))
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = TEXTURE
		emitter.Color = DROP_COLOR
		emitter.Size = NumberSequence.new(0.42)
		emitter.Squash = NumberSequence.new(3)
		emitter.Transparency = NumberSequence.new(0.35)
		emitter.LightInfluence = 1
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
		emitter.Speed = NumberRange.new(FALL_SPEED)
		emitter.Rotation = NumberRange.new(0)
		emitter.Enabled = false
		emitter.Parent = part
		table.insert(cells, { Part = part, Emitter = emitter })
	end
	local holder = createPart(Vector3.one)
	for _ = 1, SPLASHES do
		local attachment = Instance.new("Attachment")
		attachment.Parent = holder
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = TEXTURE
		emitter.Color = DROP_COLOR
		emitter.Size = NumberSequence.new(0.18, 0.3)
		emitter.Transparency = NumberSequence.new(0.3, 1)
		emitter.LightInfluence = 1
		emitter.Speed = NumberRange.new(5, 8)
		emitter.SpreadAngle = Vector2.new(50, 50)
		emitter.Acceleration = Vector3.yAxis * -50
		emitter.Lifetime = NumberRange.new(0.2, 0.3)
		emitter.Enabled = false
		emitter.Parent = attachment
		table.insert(splashes, { Attachment = attachment, Emitter = emitter })
	end
	newFolder.Parent = workspace
end

-- The highest thing at a place, from far above the camera down to well below it.
local function findTop(place: Vector3): RaycastResult?
	return workspace:Raycast(
		place + Vector3.yAxis * LOOK_UP,
		Vector3.yAxis * -(LOOK_UP + 200),
		params
	)
end

-- Whether something is over the camera's head.
function Module.isCovered(): boolean
	return workspace:Raycast(
		workspace.CurrentCamera.CFrame.Position,
		Vector3.yAxis * LOOK_UP,
		params
	) ~= nil
end

-- Sets how hard it rains, from 0 to 1.
function Module.setStrength(newStrength: number)
	strength = newStrength
	if strength > 0 and not folder then
		build()
	elseif strength == 0 and folder then
		folder:Destroy()
		folder = nil
		table.clear(cells)
		table.clear(splashes)
	end
end

local function followCamera()
	local eye = workspace.CurrentCamera.CFrame.Position
	-- Whole steps, so that a cell looks at the same spot while the camera is still.
	local corner = Vector3.new(eye.X // CELL_SIZE, 0, eye.Z // CELL_SIZE) * CELL_SIZE
	for index, cell in cells do
		local x, z = (index - 1) % columns, (index - 1) // columns
		local middle = corner
			+ Vector3.new(x - columns / 2 + 0.5, 0, z - columns / 2 + 0.5) * CELL_SIZE
		local place = Vector3.new(middle.X, eye.Y, middle.Z)
		local top = findTop(place)
		local fall = eye.Y + HEIGHT - (if top then top.Position.Y else eye.Y - 60)
		local isOpen = fall > 2
		cell.Emitter.Enabled = isOpen
		if isOpen then
			cell.Part.Position = place + Vector3.yAxis * HEIGHT
			cell.Emitter.Lifetime = NumberRange.new(math.min(fall, 70) / FALL_SPEED)
			cell.Emitter.Rate = RATE * strength
		end
	end
end

local function splash()
	local eye = workspace.CurrentCamera.CFrame.Position
	local reach = columns * CELL_SIZE / 2
	for _ = 1, math.ceil(3 * strength) do
		local place = eye
			+ Vector3.new(random:NextNumber(-reach, reach), 0, random:NextNumber(-reach, reach))
		local top = findTop(place)
		if top and math.abs(top.Position.Y - eye.Y) < 40 then
			local choice = splashes[nextSplash]
			nextSplash = nextSplash % #splashes + 1
			choice.Attachment.WorldPosition = top.Position + Vector3.yAxis * 0.1
			choice.Emitter:Emit(2)
		end
	end
end

local sinceLook, sinceSplash = math.huge, 0
function Module.step(seconds: number)
	if not folder then
		return
	end
	sinceLook += seconds
	if sinceLook >= LOOK_SECONDS then
		sinceLook = 0
		followCamera()
	end
	sinceSplash += seconds
	if sinceSplash >= SPLASH_SECONDS then
		sinceSplash = 0
		splash()
	end
end

return Module

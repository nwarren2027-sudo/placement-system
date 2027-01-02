--!strict

--[[
	Where furniture may go in a home. The server decides with these rules, and the client
	uses the same ones to show the answer before asking.

	They read attributes: Mount on each piece, Surface ("Floor" or "Wall") on the parts of
	the home, and Entrance on the home, the spot where people come in.
]]

-- "Surface" pieces stand on other furniture, or on the floor.
export type Mount = "Floor" | "Rug" | "Wall" | "Surface"
-- A piece's box, and where its middle is from the piece's pivot.
export type Shape = { Size: Vector3, Center: CFrame }

const NO_ROOM = "There's no room there."
-- Pieces may touch and overlap this much, so chairs can tuck in.
const SLACK, SLACK_SHARE = 0.6, 0.4
const DOOR_CLEARANCE = 3
const MAX_SKIPS = 24

local Module = {}

function Module.getShape(model: Model): Shape
	local box, size = model:GetBoundingBox()
	return { Size = size, Center = model:GetPivot():ToObjectSpace(box) }
end

-- The piece of furniture that this part belongs to.
function Module.findPiece(part: Instance): Model?
	local parent: Instance? = part
	while parent and parent ~= workspace do
		if parent:GetAttribute("PieceId") then
			return parent :: Model
		end
		parent = parent.Parent
	end
	return nil
end

function Module.getMount(piece: Model?): Mount?
	return piece and piece:GetAttribute("Mount") :: any
end

-- The first thing along the ray that is accepted. It passes through everything else.
function Module.cast(
	origin: Vector3,
	direction: Vector3,
	ignored: Instance?,
	accepts: (part: BasePart) -> boolean
): RaycastResult?
	local skipped = {} :: { Instance }
	if ignored then
		table.insert(skipped, ignored)
	end
	local params = RaycastParams.new()
	params.IgnoreWater = true
	for _ = 1, MAX_SKIPS do
		params.FilterDescendantsInstances = skipped
		local hit = workspace:Raycast(origin, direction, params)
		if not hit or accepts(hit.Instance :: BasePart) then
			return hit
		end
		table.insert(skipped, hit.Instance)
	end
	return nil
end

local function isNotRug(part: BasePart): boolean
	return Module.getMount(Module.findPiece(part)) ~= "Rug"
end

local function castDown(position: Vector3, ignored: Instance?): RaycastResult?
	return Module.cast(position + Vector3.yAxis * 0.5, Vector3.yAxis * -1, ignored, isNotRug)
end

local function getCorners(size: Vector3): { Vector2 }
	local x, y = size.X / 2, size.Y / 2
	return { Vector2.new(-x, -y), Vector2.new(x, -y), Vector2.new(-x, y), Vector2.new(x, y) }
end

-- The height of what would hold the piece up, or nil when nothing would.
local function findSupport(
	home: Model,
	mount: Mount,
	shape: Shape,
	frame: CFrame,
	moving: Model?
): number?
	local box = frame * shape.Center
	local size = shape.Size
	if mount == "Surface" then
		local hit = castDown(frame.Position, moving)
		if not hit or hit.Normal.Y < 0.9 or not hit.Instance:IsDescendantOf(home) then
			return nil
		end
		local isStacked = Module.getMount(Module.findPiece(hit.Instance)) == "Surface"
		return if isStacked then nil else hit.Position.Y
	elseif mount == "Wall" then
		for _, corner in getCorners(size) do
			local from = box * Vector3.new(corner.X * 0.9, corner.Y * 0.9, 0)
			local reach = -box.LookVector * (size.Z / 2 + 0.25)
			local hit = Module.cast(from, reach, moving, function()
				return true
			end)
			if not hit or hit.Instance:GetAttribute("Surface") ~= "Wall" then
				return nil
			end
		end
		return frame.Y
	end
	local height = -math.huge
	for _, corner in getCorners(Vector3.new(size.X, size.Z, 0)) do
		local point = box * Vector3.new(corner.X * 0.9, 0, corner.Y * 0.9)
		local hit = castDown(Vector3.new(point.X, frame.Y, point.Z), moving)
		if not hit or hit.Instance:GetAttribute("Surface") ~= "Floor" then
			return nil
		end
		height = math.max(height, hit.Position.Y)
	end
	return height
end

local function findProblem(
	home: Model,
	mount: Mount,
	shape: Shape,
	frame: CFrame,
	moving: Model?
): string?
	local box, size = frame * shape.Center, shape.Size
	local entrance = home:GetAttribute("Entrance")
	if typeof(entrance) == "CFrame" and (mount == "Floor" or mount == "Surface") then
		local way = box:PointToObjectSpace(home:GetPivot() * entrance.Position)
		local x = math.max(math.abs(way.X) - size.X / 2, 0)
		local z = math.max(math.abs(way.Z) - size.Z / 2, 0)
		if x * x + z * z < DOOR_CLEARANCE ^ 2 then
			return "Keep the front door clear."
		end
	end
	local slack = (size * SLACK_SHARE):Min(Vector3.one * SLACK)
	local params = OverlapParams.new()
	if moving then
		params.FilterDescendantsInstances = { moving }
	end
	for _, part in workspace:GetPartBoundsInBox(box, size - slack, params) do
		if part:IsDescendantOf(home) then
			local piece = Module.findPiece(part)
			local other = Module.getMount(piece)
			local canShare = if piece
				then (mount == "Rug") ~= (other == "Rug")
				else part:GetAttribute("Surface") == "Floor"
			if not canShare then
				return NO_ROOM
			end
		elseif mount == "Floor" then
			local character = part:FindFirstAncestorWhichIsA("Model")
			if character and character:FindFirstChildOfClass("Humanoid") then
				return "Someone is standing there."
			end
		end
	end
	return nil
end

--[[
	Checks a spot for a piece. frame is where its pivot would be, upright. Returns that
	frame resting on what holds it up, or nil and why it can't go there. moving is the
	piece itself when it is already in the home.
]]
function Module.resolve(
	home: Model,
	mount: Mount,
	shape: Shape,
	frame: CFrame,
	moving: Model?
): (CFrame?, string?)
	local height = findSupport(home, mount, shape, frame, moving)
	if not height then
		return nil, if mount == "Wall" then "It needs a flat wall." else NO_ROOM
	end
	local rested = frame + Vector3.yAxis * (height - frame.Y)
	local problem = findProblem(home, mount, shape, rested, moving)
	if problem then
		return nil, problem
	end
	return rested, nil
end

-- Whether something else stands on this piece.
function Module.isHoldingUp(home: Model, piece: Model): boolean
	for _, other in home:GetChildren() do
		if other ~= piece and other:IsA("Model") and Module.getMount(other) == "Surface" then
			local hit = castDown(other:GetPivot().Position, other)
			if hit and hit.Instance:IsDescendantOf(piece) then
				return true
			end
		end
	end
	return false
end

return Module

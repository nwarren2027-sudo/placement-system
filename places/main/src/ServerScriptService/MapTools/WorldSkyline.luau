--!strict

--[[
	Makes a few plain blocks for each building, for players who are too far away to have
	the real one streamed in. SkylineClientService hides a building's blocks up close.
]]

const CollectionService = game:GetService("CollectionService")

const WorldRoads = require("./WorldRoads")

const TAG = "SkylineShell"
const MIN_THICKNESS = 8
-- Blocks that reach this much of a building's height show its shape well enough.
const ENOUGH_HEIGHT = 0.6
-- Keeps a block inside the walls it stands in for, where both are loaded.
const INSET = 1
const WALL_COLOR = Color3.fromRGB(196, 186, 170)
const ROOF_COLOR = Color3.fromRGB(74, 74, 76)

type Measured = { Bottom: number, Top: number, BlockTop: number, Blocks: { Part } }

local Module = {}

local function getHalfHeight(part: BasePart): number
	local up = part.CFrame:VectorToObjectSpace(Vector3.yAxis) * part.Size
	return (math.abs(up.X) + math.abs(up.Y) + math.abs(up.Z)) / 2
end

local function measure(building: Model): Measured
	local measured = { Bottom = math.huge, Top = -math.huge, BlockTop = -math.huge, Blocks = {} }
	for _, part in building:GetDescendants() do
		if not part:IsA("BasePart") or part.Transparency > 0.9 then
			continue
		end
		local top = part.Position.Y + getHalfHeight(part)
		measured.Top = math.max(measured.Top, top)
		measured.Bottom = math.min(measured.Bottom, part.Position.Y * 2 - top)
		local thickness = math.min(part.Size.X, part.Size.Y, part.Size.Z)
		if part:IsA("Part") and thickness >= MIN_THICKNESS then
			measured.BlockTop = math.max(measured.BlockTop, top)
			table.insert(measured.Blocks, part)
		end
	end
	return measured
end

-- The color that covers the most of the parts with one of these names.
local function getMainColor(building: Model, names: { string }, default: Color3): Color3
	local areas: { [string]: number? } = {}
	local best, bestArea = default, 0
	for _, part in building:GetDescendants() do
		if part:IsA("BasePart") and table.find(names, part.Name) then
			local key = part.Color:ToHex()
			local size = part.Size
			local area = (areas[key] or 0)
				+ math.max(size.X * size.Y, size.Y * size.Z, size.X * size.Z)
			areas[key] = area
			if area > bestArea then
				best, bestArea = part.Color, area
			end
		end
	end
	return best
end

local function copyBlock(building: Model, block: Part, parent: Instance)
	local copy = block:Clone()
	for _, child in copy:GetChildren() do
		if child.Name ~= "LitRooms" then
			child:Destroy()
		end
	end
	copy.Size -= Vector3.one * INSET
	if copy.Name == "UpperFloors" then
		-- It fills a building behind its walls, which give the color seen from outside.
		copy.Color = getMainColor(building, { "Wall" }, copy.Color)
	end
	if copy.Material == Enum.Material.Glass then
		copy.Material = Enum.Material.SmoothPlastic
		copy.Transparency = 0
	end
	copy.Parent = parent
end

local function addRoomBlocks(building: Model, measured: Measured, parent: Instance)
	local frame = building:GetAttribute("RoomFrame")
	local room = building:GetAttribute("RoomSize")
	if typeof(frame) ~= "CFrame" or typeof(room) ~= "Vector3" then
		return
	end
	const ROOF_SHARE = 0.2
	local height = measured.Top - frame.Position.Y
	local wallHeight = height * (1 - ROOF_SHARE)
	local walls = Vector3.new(room.X, wallHeight, room.Z)
	local wallColor = getMainColor(building, { "Wall" }, WALL_COLOR)
	WorldRoads.createBox("Walls", walls, frame * CFrame.new(0, wallHeight / 2, 0), wallColor).Parent =
		parent
	local roof = Vector3.new(room.X * 0.9, height * ROOF_SHARE - INSET, room.Z * 0.9)
	local roofFrame = frame * CFrame.new(0, wallHeight + roof.Y / 2, 0)
	local roofColor = getMainColor(building, { "Roof", "RoofTop" }, ROOF_COLOR)
	WorldRoads.createBox("Roof", roof, roofFrame, roofColor).Parent = parent
end

--[[
	Run it once the buildings are finished and lit.
]]
function Module.buildAsync(root: Instance)
	local skyline = Instance.new("Model")
	skyline.Name = "Skyline"
	skyline.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	for index, building in root:GetDescendants() do
		if index % 4000 == 0 then
			task.wait()
		end
		if not building:IsA("Model") or not building:GetAttribute("BuildingId") then
			continue
		end
		local shell = Instance.new("Model")
		shell.Name = building.Name
		local measured = measure(building)
		local height = measured.Top - measured.Bottom
		if measured.BlockTop > measured.Bottom + height * ENOUGH_HEIGHT then
			for _, block in measured.Blocks do
				copyBlock(building, block, shell)
			end
		else
			addRoomBlocks(building, measured, shell)
		end
		for _, block in shell:GetChildren() do
			if block:IsA("BasePart") then
				block.CanCollide = false
				block.CanQuery = false
				block.CanTouch = false
				block.CastShadow = false
			end
		end
		if shell:FindFirstChildWhichIsA("BasePart") then
			CollectionService:AddTag(shell, TAG)
			shell.Parent = skyline
		end
	end
	skyline.Parent = root
end

return Module

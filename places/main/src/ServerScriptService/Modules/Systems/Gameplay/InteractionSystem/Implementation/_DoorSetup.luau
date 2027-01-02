--!strict

const TweenService = game:GetService("TweenService")

const InteractionServerService = require("../SystemPackage/InteractionServerService")

const KIND = "HouseDoor"
-- The map builder leaves every house door standing open by this much.
const SWING = math.rad(100)
const SWING_TIME = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local Module = {}

local doors = {} :: { [BasePart]: { Open: CFrame, Closed: CFrame, IsOpen: boolean }? }

local function setSolid(door: BasePart, isSolid: boolean)
	door.CanCollide = isSolid
	door.CanQuery = isSolid
end

local function addDoor(door: BasePart)
	local open = door.CFrame
	local hinge = CFrame.new(door.Size.X / 2, 0, 0)
	local closed = open * hinge:Inverse() * CFrame.Angles(0, SWING, 0) * hinge
	doors[door] = { Open = open, Closed = closed, IsOpen = false }
	door.CFrame = closed
	setSolid(door, true)
end

local function useDoor(_: Player, target: PVInstance): string?
	local door = target :: BasePart
	local state = doors[door]
	if not state then
		return nil
	end
	state.IsOpen = not state.IsOpen
	InteractionServerService:SetActionText(door, if state.IsOpen then "Close" else "Open")
	-- Solid only once shut, so a swinging door never shoves or traps anyone.
	setSolid(door, false)
	local goal = { CFrame = if state.IsOpen then state.Open else state.Closed }
	local swing = TweenService:Create(door, SWING_TIME, goal)
	swing.Completed:Once(function(playback)
		if playback == Enum.PlaybackState.Completed then
			setSolid(door, not state.IsOpen)
		end
	end)
	swing:Play()
	return nil
end

function Module:Init()
	InteractionServerService:Register(KIND, {
		ActionText = "Open",
		ObjectText = "Door",
		MaxDistance = 8,
		Use = useDoor,
	})
	-- The front doors of homes for sale stay shut. They open a screen instead.
	for _, kind in { KIND, "Home" } do
		for _, door in InteractionServerService:GetTargets(kind) do
			if door:IsA("BasePart") then
				addDoor(door)
			end
		end
	end
end

return Module

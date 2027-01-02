--!strict

-- Opens and closes the city's stores by the hour, with a sign at each entrance.

const CollectionService = game:GetService("CollectionService")

const DayNightSharedService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/DayNightSystem/SystemPackage/DayNightSharedService"
)
const HoursCatalog = require("./HoursCatalog")
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const OpeningHours = require("../SystemPackage/OpeningHours")

type Store = {
	Hours: OpeningHours.Hours,
	Targets: { Instance },
	Signs: { TextLabel },
	IsOpen: boolean?,
}

const UPDATE_SECONDS = 1
-- From the foot of an entrance, over the heads of people.
const SIGN_HEIGHT = 8.6
const SIGN_SIZE = Vector3.new(3.4, 1.3, 0.12)
const OPEN_COLOR, CLOSED_COLOR = Color3.fromHex("39D6C7"), Color3.fromHex("FF6B64")

local Module = {}

-- By building.
local stores = {} :: { [Instance]: Store }

-- No model in the city's library is a sign that can change, so this one is a part.
local function createSign(frame: BasePart, middle: Vector3): TextLabel
	local part = Instance.new("Part")
	part.Name = "OpenSign"
	part.Size = SIGN_SIZE
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
	part.CastShadow = false
	part.Color = Color3.fromRGB(24, 28, 34)
	part.Material = Enum.Material.SmoothPlastic
	local outward = frame.CFrame.LookVector
	part.CFrame = CFrame.lookAlong(
		middle
			+ Vector3.yAxis * (SIGN_HEIGHT - frame.Size.Y / 2)
			+ outward * ((frame.Size.Z + SIGN_SIZE.Z) / 2 + 0.02),
		outward
	)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0
	gui.MaxDistance = 160
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.BuilderSansBold
	label.TextSize = 58
	label.Parent = gui
	part.Parent = frame.Parent
	return label
end

local function findHours(target: Instance): (Instance?, OpeningHours.Hours?)
	local building = target.Parent
	while building and building ~= workspace do
		local hours = HoursCatalog.Stores[building.Name]
		if hours then
			return building, hours
		end
		building = building.Parent
	end
	return target.Parent, HoursCatalog.Kinds[target:GetAttribute("Interaction") :: string]
end

local function addTarget(target: Instance)
	if not HoursCatalog.ClosingKinds[target:GetAttribute("Interaction") :: string] then
		return
	end
	local building, hours = findHours(target)
	if not building or not hours then
		return
	end
	local store = stores[building]
	if not store then
		local new: Store = { Hours = hours, Targets = {}, Signs = {} }
		-- One stands on each side of the entrance.
		local frames = {} :: { BasePart }
		for _, child in building:GetChildren() do
			if child.Name == "DoorFrame" and child:IsA("BasePart") then
				table.insert(frames, child)
			end
		end
		if #frames == 2 then
			local middle = (frames[1].Position + frames[2].Position) / 2
			table.insert(new.Signs, createSign(frames[1], middle))
		end
		stores[building] = new
		store = new
	end
	table.insert(store.Targets, target)
end

local function update()
	local now = DayNightSharedService:GetNow()
	for _, store in stores do
		local isOpen = OpeningHours.isOpen(store.Hours, now)
		if store.IsOpen == isOpen then
			continue
		end
		store.IsOpen = isOpen
		local opens = OpeningHours.format(store.Hours.Opens)
		for _, target in store.Targets do
			InteractionServerService:SetClosed(
				target,
				if isOpen then nil else `Closed until {opens}`
			)
		end
		for _, label in store.Signs do
			label.Text = if isOpen then "OPEN" else "CLOSED"
			label.TextColor3 = if isOpen then OPEN_COLOR else CLOSED_COLOR
		end
	end
end

function Module:Start()
	for _, target in CollectionService:GetTagged("Interactable") do
		addTarget(target)
	end
	task.spawn(function()
		while true do
			update()
			task.wait(UPDATE_SECONDS)
		end
	end)
end

return Module

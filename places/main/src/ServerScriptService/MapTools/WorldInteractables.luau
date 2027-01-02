--!strict

--[[
	Marks the things players can use, for InteractionSystem to find, and adds the public
	lockers. It can also run by itself on a finished map.
]]

const CollectionService = game:GetService("CollectionService")

const DealerCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/GarageSystem/Implementation/DealerCatalog"
)
const WorldProps = require("./WorldProps")

const TAG = "Interactable"
const KIND_ATTRIBUTE = "Interaction"
const KINDS = {
	ATM = "ATM",
	CashRegister = "Register",
	Dresser = "Storage",
	GarageKiosk = "Garage",
	ServiceKiosk = "Service",
	StorageLocker = "Storage",
	VaultDoor = "Vault",
} :: { [string]: string? }

-- A row beside the spawn plaza's park, facing the spawn.
const LOCKERS = { Start = Vector3.new(-1052, 10, -1222), Count = 4, Width = 2.2 }

-- Garages are beside each parking lot's driveway, facing the cars. Car service is between a gas
-- station's pumps and its store, off to one side of the door. The sign covers the model's own screens.
const KIOSK_SCALE = 0.75
const KIOSK_SIDE = 15
const KIOSK_SIGN = { Size = Vector3.new(2.55, 4.3, 1.56), Height = 4.5 }
const SERVICE_SIDE = 6
const SERVICE_BEHIND = 1.5
-- From the middle of a pump canopy to the ground.
const CANOPY_HEIGHT = 18.2
type Sign = { Color: Color3, Lines: { { Text: string, Y: number, Height: number } } }
const GARAGE_SIGN: Sign = {
	Color = Color3.fromRGB(28, 84, 150),
	Lines = {
		{ Text = "P", Y = 0.1, Height = 0.42 },
		{ Text = "GARAGE", Y = 0.56, Height = 0.16 },
		{ Text = "Your cars", Y = 0.74, Height = 0.1 },
	},
}
const SERVICE_SIGN: Sign = {
	Color = Color3.fromRGB(176, 74, 24),
	Lines = {
		{ Text = "CAR", Y = 0.12, Height = 0.2 },
		{ Text = "SERVICE", Y = 0.34, Height = 0.18 },
		{ Text = "Repair", Y = 0.6, Height = 0.1 },
		{ Text = "Paint and parts", Y = 0.73, Height = 0.1 },
	},
}

local Module = {}

local function placeLockers(root: Instance)
	local old = root:FindFirstChild("PublicLockers")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "PublicLockers"
	for index = 0, LOCKERS.Count - 1 do
		local position = LOCKERS.Start + Vector3.zAxis * index * LOCKERS.Width
		local frame = CFrame.lookAlong(position, -Vector3.xAxis)
		WorldProps.place("Locker", frame, folder).Name = "StorageLocker"
	end
	folder.Parent = root
end

local function placeKiosk(name: string, text: Sign, frame: CFrame, parent: Instance)
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local kiosk = WorldProps.place("Kiosk", frame, parent)
	kiosk.Name = name
	kiosk:ScaleTo(KIOSK_SCALE)

	local sign = Instance.new("Part")
	sign.Name = "Sign"
	sign.Anchored = true
	sign.CanCollide = false
	sign.CanQuery = false
	sign.CanTouch = false
	sign.Color = text.Color
	sign.Material = Enum.Material.SmoothPlastic
	sign.Size = KIOSK_SIGN.Size
	sign.CFrame = frame * CFrame.new(0, KIOSK_SIGN.Height, 0)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0.3
		for _, line in text.Lines do
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromScale(0.08, line.Y)
			label.Size = UDim2.fromScale(0.84, line.Height)
			label.Font = Enum.Font.GothamBold
			label.Text = line.Text
			label.TextColor3 = Color3.new(1, 1, 1)
			label.TextScaled = true
			label.Parent = gui
		end
		gui.Parent = sign
	end
	sign.Parent = kiosk
end

local function placeGarage(lot: Instance)
	local surface = lot:FindFirstChild("Surface") :: BasePart
	local driveway = lot:FindFirstChild("Driveway") :: BasePart
	local side = math.sign(surface.CFrame:PointToObjectSpace(driveway.Position).X)
	local place = Vector3.new(side * (surface.Size.X / 2 - 1), surface.Size.Y / 2, KIOSK_SIDE)
	local frame = CFrame.lookAlong(
		surface.CFrame:PointToWorldSpace(place),
		surface.CFrame.RightVector * -side
	)
	placeKiosk("GarageKiosk", GARAGE_SIGN, frame, lot)
end

local function placeService(canopy: BasePart)
	local place = Vector3.new(
		canopy.Size.X / 2 - SERVICE_SIDE,
		-CANOPY_HEIGHT,
		canopy.Size.Z / 2 + SERVICE_BEHIND
	)
	local frame = canopy.CFrame * CFrame.new(place)
	placeKiosk("ServiceKiosk", SERVICE_SIGN, frame, canopy.Parent :: Instance)
end

local function getKind(item: Instance): string?
	if item:IsA("Model") then
		if item.Name == "CashRegister" and DealerCatalog.getDealer(item) then
			return "Dealer"
		end
		return KINDS[item.Name]
	end
	-- Only houses have wooden doors with rooms behind them. Glass office doors are scenery.
	local isHouseDoor = item:IsA("BasePart")
		and item.Name == "Door"
		and item.Material == Enum.Material.Wood
	return if isHouseDoor then "HouseDoor" else nil
end

function Module.mark(root: Instance): { [string]: number }
	placeLockers(root)
	for _, item in root:GetDescendants() do
		if item:IsA("Model") and item.Name == "ParkingLot" then
			placeGarage(item)
		elseif item:IsA("BasePart") and item.Name == "PumpCanopy" then
			placeService(item)
		end
	end
	local counts = {}
	for _, item in root:GetDescendants() do
		local kind = getKind(item)
		if kind then
			item:SetAttribute(KIND_ATTRIBUTE, kind)
			CollectionService:AddTag(item, TAG)
			counts[kind] = (counts[kind] or 0) + 1
		end
	end
	return counts
end

return Module

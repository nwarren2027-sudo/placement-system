--!strict

--[[
	Marks the things players can use, for InteractionSystem to find, and adds the public
	lockers. It can also run by itself on a finished map.
]]

const CollectionService = game:GetService("CollectionService")

const BusinessCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Economy/BusinessSystem/Implementation/BusinessCatalog"
)
const DealerCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/GarageSystem/Implementation/DealerCatalog"
)
const WorldHomes = require("./WorldHomes")
const WorldProps = require("./WorldProps")

const TAG = "Interactable"
const KIND_ATTRIBUTE = "Interaction"
const KINDS = {
	ATM = "ATM",
	CashRegister = "Register",
	Dresser = "Storage",
	BusinessKiosk = "Business",
	DockKiosk = "Dock",
	GarageKiosk = "Garage",
	JobKiosk = "JobBoard",
	ServiceKiosk = "Service",
	StorageLocker = "Storage",
	VaultDoor = "Vault",
} :: { [string]: string? }

-- A row beside the spawn plaza's park, facing the spawn.
const LOCKERS = { Start = Vector3.new(-1052, 10, -1222), Count = 4, Width = 2.2 }

-- Garages and job boards are on each side of a parking lot's driveway, facing the cars. Car service is between a gas
-- station's pumps and its store, off to one side of the door. The sign covers the model's own screens.
const KIOSK_SCALE = 0.75
const KIOSK_SIDE = 15
const KIOSK_SIGN = { Size = Vector3.new(2.55, 4.3, 1.56), Height = 4.5 }
const DOCK_SIDE = 3
-- Docks without a gate that stands clear on open ground.
const DOCK_SPOTS = {
	BlackwaterDock = CFrame.lookAlong(Vector3.new(703.5, 5.9, 2855), Vector3.xAxis * -1),
	GullHarborDock = CFrame.lookAlong(Vector3.new(80, 8.5, 100.5), Vector3.zAxis * -1),
	PrisonDock = CFrame.lookAlong(Vector3.new(2911, 5, -3092), Vector3.xAxis * -1),
} :: { [string]: CFrame? }
const SERVICE_SIDE = 6
const SERVICE_BEHIND = 1.5
-- From the middle of a pump canopy to the ground.
const CANOPY_HEIGHT = 18.2
type Sign = {
	Color: Color3,
	TextColor: Color3?,
	Lines: { { Text: string, Y: number, Height: number } },
}
const GARAGE_SIGN: Sign = {
	Color = Color3.fromRGB(28, 84, 150),
	Lines = {
		{ Text = "P", Y = 0.1, Height = 0.42 },
		{ Text = "GARAGE", Y = 0.56, Height = 0.16 },
		{ Text = "Your cars", Y = 0.74, Height = 0.1 },
	},
}
const DOCK_SIGN: Sign = {
	Color = Color3.fromRGB(20, 112, 120),
	Lines = {
		{ Text = "⚓", Y = 0.1, Height = 0.4 },
		{ Text = "BOATS", Y = 0.56, Height = 0.18 },
		{ Text = "Your dock", Y = 0.76, Height = 0.1 },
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

-- Turquoise writing on a dark screen, as in the owner's picture of a job board.
const JOB_SIGN: Sign = {
	Color = Color3.fromRGB(16, 32, 42),
	TextColor = Color3.fromRGB(70, 235, 220),
	Lines = {
		{ Text = "📋", Y = 0.08, Height = 0.4 },
		{ Text = "JOBS", Y = 0.52, Height = 0.22 },
		{ Text = "Find work", Y = 0.77, Height = 0.1 },
	},
}
const BUSINESS_SIGN: Sign = {
	Color = Color3.fromRGB(84, 52, 132),
	Lines = {
		{ Text = "🏪", Y = 0.08, Height = 0.4 },
		{ Text = "BUSINESS", Y = 0.54, Height = 0.18 },
		{ Text = "Buy or manage", Y = 0.76, Height = 0.1 },
	},
}
const HOME_SIGN: Sign = {
	Color = Color3.fromRGB(18, 120, 112),
	Lines = {
		{ Text = "🏠", Y = 0.1, Height = 0.4 },
		{ Text = "HOMES", Y = 0.56, Height = 0.18 },
		{ Text = "Buy or enter", Y = 0.76, Height = 0.1 },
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

local function placeKiosk(name: string, text: Sign, frame: CFrame, parent: Instance): Model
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
		gui.LightInfluence = if text.TextColor then 0 else 0.3
		for _, line in text.Lines do
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromScale(0.08, line.Y)
			label.Size = UDim2.fromScale(0.84, line.Height)
			label.Font = Enum.Font.GothamBold
			label.Text = line.Text
			label.TextColor3 = text.TextColor or Color3.new(1, 1, 1)
			label.TextScaled = true
			label.Parent = gui
		end
		gui.Parent = sign
	end
	sign.Parent = kiosk
	return kiosk
end

local function placeGarage(lot: Instance)
	local surface = lot:FindFirstChild("Surface") :: BasePart
	local driveway = lot:FindFirstChild("Driveway") :: BasePart
	local side = math.sign(surface.CFrame:PointToObjectSpace(driveway.Position).X)
	local function place(name: string, sign: Sign, along: number)
		local spot = Vector3.new(side * (surface.Size.X / 2 - 1), surface.Size.Y / 2, along)
		local frame = CFrame.lookAlong(
			surface.CFrame:PointToWorldSpace(spot),
			surface.CFrame.RightVector * -side
		)
		placeKiosk(name, sign, frame, lot)
	end
	place("GarageKiosk", GARAGE_SIGN, KIOSK_SIDE)
	place("JobKiosk", JOB_SIGN, -KIOSK_SIDE)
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

-- Beside a pier's gate, facing the land, on whatever is there to stand on.
local function placeDock(pier: Model)
	local posts = {}
	for _, post in pier:GetChildren() do
		if post.Name == "GatePost" and post:IsA("BasePart") then
			table.insert(posts, post.Position)
		end
	end
	if #posts < 2 then
		return
	end
	local flat = Vector3.new(1, 0, 1)
	local gate = (posts[1] + posts[2]) / 2
	local across = ((posts[2] - posts[1]) * flat).Unit
	local inland = across:Cross(Vector3.yAxis)
	if inland:Dot(gate - pier:GetBoundingBox().Position) < 0 then
		inland = -inland
	end
	local old = pier:FindFirstChild("DockKiosk")
	if old then
		old:Destroy()
	end
	local params = RaycastParams.new()
	params.IgnoreWater = true
	for _, out in { DOCK_SIDE, DOCK_SIDE * 2 } do
		for _, side in { posts[2] + across * out, posts[1] - across * out } do
			local hit = workspace:Raycast(side + inland * 2, Vector3.yAxis * -16, params)
			local isClear = hit
				and math.abs(hit.Normal.Y) > 0.8
				and #workspace:GetPartBoundsInBox(
						CFrame.lookAlong(hit.Position + Vector3.yAxis * 4, inland),
						Vector3.new(3, 6, 3)
					)
					== 0
			if hit and isClear then
				placeKiosk("DockKiosk", DOCK_SIGN, CFrame.lookAlong(hit.Position, inland), pier)
				return
			end
		end
	end
end

-- The boat dealer's counters came without a register.
local function placeBoatDesk(building: Model)
	if building:FindFirstChild("CashRegister", true) then
		return
	end
	local counter = building:FindFirstChild("ShopCounter", true) :: Model?
	if counter then
		local box, size = counter:GetBoundingBox()
		local top = counter:GetPivot().Rotation + box.Position + Vector3.yAxis * size.Y / 2
		WorldProps.place("CashRegister", top, building)
	end
end

-- A stand by the way into each business players can own.
local function placeBusinesses(root: Instance)
	local byBuilding = {} :: { [string]: string? }
	for id, business in BusinessCatalog.Businesses :: { [string]: any } do
		byBuilding[business.BuildingId] = id
	end
	for _, building in root:GetDescendants() do
		local buildingId = building:GetAttribute("BuildingId")
		local id = if typeof(buildingId) == "string" then byBuilding[buildingId] else nil
		if not id or not building:IsA("Model") then
			continue
		end
		local old = building:FindFirstChild("BusinessKiosk")
		if old then
			old:Destroy()
		end
		local spot = WorldHomes.findSignSpot(building)
		if spot then
			local kiosk = placeKiosk("BusinessKiosk", BUSINESS_SIGN, spot, building)
			kiosk:SetAttribute("Business", id)
			kiosk:SetAttribute("ObjectText", building.Name)
		else
			warn(`[Map] No room for a stand at {building.Name}`)
		end
	end
end

local function getKind(item: Instance): string?
	if item:GetAttribute("Property") then
		return "Home"
	end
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
		elseif item:IsA("Model") and item.Name == "Bluewater Boats" then
			placeBoatDesk(item)
		elseif item:IsA("Model") and DOCK_SPOTS[item.Name] then
			placeKiosk("DockKiosk", DOCK_SIGN, DOCK_SPOTS[item.Name] :: CFrame, item)
		elseif item.Name ~= "BeachAccess" and item:FindFirstChild("PierDeck") then
			placeDock(item :: Model)
		elseif item.Name == "BoatSpawn" then
			CollectionService:AddTag(item, item.Name)
		elseif item:IsA("BasePart") and item.Name == "PumpCanopy" then
			placeService(item)
		end
	end
	local missing = WorldHomes.mark(root, function(name, frame, building)
		return placeKiosk(name, HOME_SIGN, frame, building)
	end)
	if #missing > 0 then
		warn(`[Map] No way into {table.concat(missing, ", ")}`)
	end
	placeBusinesses(root)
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

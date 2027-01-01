--!strict

--[[
	Sets up the sky and air, and marks what lights up after dark. DayNightClientService
	moves the sun and switches whatever carries these tags.
]]

const CollectionService = game:GetService("CollectionService")
const Lighting = game:GetService("Lighting")

const WorldArchitecture = require("./WorldArchitecture")

local rgb = Color3.fromRGB

const SEED = 2026
const LIT_WINDOW_SHARE = 0.38
const LIT_BAY_SHARE = 0.24
const WARM_COLORS = { rgb(255, 184, 96), rgb(255, 200, 124), rgb(246, 166, 78), rgb(222, 212, 184) }
-- Neon panes burn white in any stronger color.
const PANE_COLORS = { rgb(128, 106, 72), rgb(122, 110, 84), rgb(130, 100, 64), rgb(116, 112, 98) }
-- Lamps outdoors, by the name of the part that holds the light.
const LAMPS = { Lamp = true, Searchlight = true, BeaconLamp = true } :: { [string]: boolean? }
const GLOWS = {
	DoorLamp = true,
	Lamp = true,
	["Meshes/Traffic_Light_Frame_Sphere001"] = true,
	["Meshes/Traffic_Light_Frame_Street_Light_Tall007"] = true,
} :: { [string]: boolean? }
const STREET_LAMPS = { StreetLamp = true, StreetLight = true } :: { [string]: boolean? }
const LAMPLIGHT = rgb(255, 214, 160)
const SIDES = {
	Enum.NormalId.Front,
	Enum.NormalId.Back,
	Enum.NormalId.Left,
	Enum.NormalId.Right,
}

local Module = {}

local function getEffect(className: string, parent: Instance): any
	local effect = parent:FindFirstChildOfClass(className)
	if effect then
		return effect
	end
	local created = Instance.new(className :: any) :: Instance
	created.Parent = parent
	return created
end

local function setUpSky()
	-- The soft style draws no sun shadows at this map's scale.
	Lighting.LightingStyle = Enum.LightingStyle.Realistic
	Lighting.PrioritizeLightingQuality = true
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.25
	Lighting.EnvironmentDiffuseScale = 0.5
	Lighting.EnvironmentSpecularScale = 0.7
	-- About as far north as southern Florida.
	Lighting.GeographicLatitude = 25.8

	local atmosphere = getEffect("Atmosphere", Lighting) :: Atmosphere
	atmosphere.Density = 0.32
	atmosphere.Offset = 0
	atmosphere.Glare = 0.15
	local bloom = getEffect("BloomEffect", Lighting) :: BloomEffect
	bloom.Intensity = 0.45
	bloom.Size = 28
	bloom.Threshold = 1.6
	local rays = getEffect("SunRaysEffect", Lighting) :: SunRaysEffect
	rays.Intensity = 0.06
	rays.Spread = 0.7
	local grade = getEffect("ColorCorrectionEffect", Lighting) :: ColorCorrectionEffect
	grade.Saturation = 0.1
	grade.Contrast = 0.06
	local clouds = getEffect("Clouds", workspace.Terrain) :: Clouds
	clouds.Cover = 0.56
	clouds.Density = 0.45
end

-- Lit rooms on one side of a glass tower, a floor and a bay at a time.
local function addLitRooms(core: BasePart, face: Enum.NormalId, random: Random)
	const BAY = 12
	local isFront = face == Enum.NormalId.Front or face == Enum.NormalId.Back
	local width = if isFront then core.Size.X else core.Size.Z
	local bays = math.max(width // BAY, 1)
	local floors = math.max(core.Size.Y // WorldArchitecture.FloorHeight, 1)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "LitRooms"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(math.min(width * 4, 1000), math.min(core.Size.Y * 4, 1000))
	gui.LightInfluence = 0
	gui.Brightness = 1.4
	gui.Enabled = false
	for floor = 0, floors - 1 do
		for bay = 0, bays - 1 do
			if random:NextNumber() > LIT_BAY_SHARE then
				continue
			end
			local room = Instance.new("Frame")
			room.BorderSizePixel = 0
			room.BackgroundColor3 = WARM_COLORS[random:NextInteger(1, #WARM_COLORS)]
			room.BackgroundTransparency = random:NextNumber(0.05, 0.45)
			room.Position = UDim2.fromScale((bay + 0.08) / bays, (floor + 0.2) / floors)
			room.Size = UDim2.fromScale(0.84 / bays, 0.6 / floors)
			room.Parent = gui
		end
	end
	gui.Parent = core
	CollectionService:AddTag(gui, "NightLight")
end

local function isTower(part: BasePart): boolean
	return part:IsA("Part")
		and part.Name == "Glass"
		and part.Shape == Enum.PartType.Block
		and part.Size.Y > 20
		and math.min(part.Size.X, part.Size.Z) > 12
end

-- House and shop windows, and the window pieces of the building kit.
local function isWindow(part: BasePart): boolean
	if part:IsA("MeshPart") then
		return part.Name == "Glass" and part:FindFirstChildOfClass("SurfaceAppearance") ~= nil
	end
	return part.Name == "Window" and part.Material == Enum.Material.Glass
end

--[[
	Run it last, on the finished map.
]]
function Module.buildAsync(root: Instance)
	setUpSky()
	local random = Random.new(SEED)
	for index, item in root:GetDescendants() do
		if index % 4000 == 0 then
			task.wait()
		end
		if item:IsA("Light") then
			local lamp = item.Parent
			local model = item:FindFirstAncestorOfClass("Model")
			if model and STREET_LAMPS[model.Name] and item:IsA("SpotLight") then
				item.Range = 46
				item.Angle = 120
				item.Brightness = 2.2
				item.Color = LAMPLIGHT
			elseif not lamp or not LAMPS[lamp.Name] then
				continue
			end
			item.Enabled = false
			CollectionService:AddTag(item, "NightLight")
		elseif not item:IsA("BasePart") then
			continue
		elseif GLOWS[item.Name] then
			item.Material = Enum.Material.SmoothPlastic
			item.Color = LAMPLIGHT
			CollectionService:AddTag(item, "NightGlow")
		elseif isTower(item) then
			for _, face in SIDES do
				addLitRooms(item, face, random)
			end
		elseif isWindow(item) and random:NextNumber() < LIT_WINDOW_SHARE then
			item:SetAttribute("NightColor", PANE_COLORS[random:NextInteger(1, #PANE_COLORS)])
			CollectionService:AddTag(item, "NightWindow")
		end
	end
end

return Module

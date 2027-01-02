--!strict

--[[
	The look of the building reference sheets, over the finished map: pink and teal gas
	stations, striped awnings, Art Deco rooflines with neon on the nightlife,
	flower planters by the doors, and sunset banners on the lamp posts. It can also run by
	itself on a finished map: what it adds goes in Style folders, which it builds again.
]]

const CollectionService = game:GetService("CollectionService")

const WorldArchitecture = require("./WorldArchitecture")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldStreetscape = require("./WorldStreetscape")

type Site = WorldArchitecture.Site
type GasLook = { Canopy: Color3, Trim: Color3, Text: Color3 }
-- A roofline, in the building's own space.
type Roofline = { Left: number, Right: number, Front: number, Back: number, Y: number }

local rgb = Color3.fromRGB

const FOLDER = "Style"
const SEED = 2727
const WHITE = rgb(248, 246, 240)
const PINK = rgb(240, 150, 176)
const HOT_PINK = rgb(255, 72, 164)
const TEAL = rgb(38, 152, 152)
const CYAN = rgb(64, 226, 255)
const RED = rgb(206, 62, 62)
const NAVY = rgb(30, 54, 84)
const CREAM = rgb(244, 230, 210)
const LAMPLIGHT = rgb(255, 214, 160)
const AWNINGS = { TEAL, RED, rgb(226, 108, 140) }
const ROOF_TRIMS = { { PINK, TEAL }, { TEAL, PINK }, { TEAL, rgb(236, 190, 120) } }
const SUNSET = ColorSequence.new({
	ColorSequenceKeypoint.new(0, rgb(116, 74, 148)),
	ColorSequenceKeypoint.new(0.45, rgb(240, 110, 140)),
	ColorSequenceKeypoint.new(1, rgb(255, 196, 104)),
})
const SCRIPT_FONT =
	Font.new("rbxasset://fonts/families/Kalam.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
const GAS_LOOKS = {
	["Palmway Gas"] = { Canopy = PINK, Trim = TEAL, Text = WHITE },
	["Sunray Fuel"] = { Canopy = WHITE, Trim = TEAL, Text = rgb(22, 104, 108) },
	["Sunray Fuel West"] = { Canopy = rgb(246, 196, 206), Trim = TEAL, Text = rgb(196, 62, 106) },
} :: { [string]: GasLook? }
const NEON_USES = { Nightclub = true, Cinema = true, Arcade = true } :: { [string]: boolean? }
const BANNER_DISTRICTS =
	{ "CommercialDistrict", "FinancialDistrict", "MarinaDistrict", "SolmareBeach" }
const BANNER_EVERY = 3

local box = WorldArchitecture.box
local cylinder = WorldArchitecture.cylinder

local Module = {}

local function getFolder(parent: Instance): Folder
	local old = parent:FindFirstChild(FOLDER)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER
	folder.Parent = parent
	return folder
end

local function makeSite(frame: CFrame, parent: Instance): Site
	return {
		Frame = frame,
		Width = 0,
		Depth = 0,
		Base = 0,
		Gap = 0,
		Walk = 0,
		WalkDrop = 0,
		-- Parts only need somewhere to go.
		Model = parent :: any,
	}
end

local function decorate(part: BasePart): BasePart
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	return part
end

local function addNeon(site: Site, center: Vector3, size: Vector3, color: Color3)
	local tube = decorate(box(site, "NeonTrim", center, size, color))
	CollectionService:AddTag(tube, "NightGlow")
end

local function addText(parent: Instance, text: string, color: Color3, size: UDim2, position: UDim2)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.FontFace = SCRIPT_FONT
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Size = size
	label.Position = position
	label.Parent = parent
end

local function addSurface(part: BasePart, face: Enum.NormalId): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0.5
	gui.MaxDistance = 350
	gui.Parent = part
	return gui
end

-- A round setting sun with a palm in front, drawn in a square.
local function addSunsetLogo(parent: Instance, position: UDim2, size: UDim2)
	local sun = Instance.new("Frame")
	sun.AnchorPoint = Vector2.new(0.5, 0.5)
	sun.BackgroundColor3 = Color3.new(1, 1, 1)
	sun.BorderSizePixel = 0
	sun.Position = position
	sun.Size = size
	sun.SizeConstraint = Enum.SizeConstraint.RelativeYY
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = sun
	local gradient = Instance.new("UIGradient")
	gradient.Color = SUNSET
	gradient.Rotation = 90
	gradient.Parent = sun
	addText(sun, "🌴", WHITE, UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.1, 0.12))
	sun.Parent = parent
end

-- A block with rounded upright corners.
local function addRoundedSlab(site: Site, center: Vector3, size: Vector3, color: Color3)
	const RADIUS = 3
	local inset = RADIUS * 2
	decorate(box(site, "Slab", center, size - Vector3.new(inset, 0, 0), color))
	decorate(box(site, "Slab", center, size - Vector3.new(0, 0, inset), color))
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local corner = Vector3.new(x * (size.X / 2 - RADIUS), 0, z * (size.Z / 2 - RADIUS))
			decorate(cylinder(site, "SlabCorner", center + corner, size.Y, inset, color))
		end
	end
end

-- White stripes on a plain awning, and a striped edge hanging at its front.
local function stripeAwning(awning: BasePart, color: Color3, parent: Instance)
	const STRIPE, TILT, DROP = 1.6, math.rad(20), 1.2
	awning.Color = color
	local width, depth = awning.Size.X, awning.Size.Z
	local onTop = makeSite(awning.CFrame, parent)
	local edge = awning.CFrame * CFrame.new(0, 0, -depth / 2) * CFrame.Angles(TILT, 0, 0)
	local hanging = makeSite(edge, parent)
	local drop = Vector3.new(0, -DROP / 2, 0)
	decorate(box(hanging, "Valance", drop, Vector3.new(width, DROP, 0.2), color))
	local count = math.max(width // (STRIPE * 2), 1)
	local pitch = width / count
	for index = 1, count do
		local x = (index - 0.5) * pitch - width / 2
		local top = Vector3.new(pitch / 2, awning.Size.Y + 0.08, depth + 0.04)
		decorate(box(onTop, "Stripe", Vector3.new(x, 0, 0), top, WHITE)).Material =
			Enum.Material.Fabric
		local front = Vector3.new(pitch / 2, DROP + 0.04, 0.28)
		decorate(box(hanging, "Stripe", drop + Vector3.new(x, 0, 0), front, WHITE))
	end
end

local function getRoofline(building: Model, frame: CFrame): Roofline?
	local line: Roofline = {
		Left = math.huge,
		Right = -math.huge,
		Front = math.huge,
		Back = -math.huge,
		Y = -math.huge,
	}
	for _, wall in building:GetChildren() do
		if wall.Name ~= "RoofWall" or not wall:IsA("BasePart") then
			continue
		end
		local at = frame:PointToObjectSpace(wall.Position)
		line.Left = math.min(line.Left, at.X - wall.Size.X / 2)
		line.Right = math.max(line.Right, at.X + wall.Size.X / 2)
		line.Front = math.min(line.Front, at.Z - wall.Size.Z / 2)
		line.Back = math.max(line.Back, at.Z + wall.Size.Z / 2)
		line.Y = math.max(line.Y, at.Y - wall.Size.Y / 2)
	end
	return if line.Left < line.Right then line else nil
end

-- Two bands around the roofline, and upright fins beside the name on the roof.
local function trimRoof(site: Site, line: Roofline, colors: { Color3 }, hasNeon: boolean)
	local width, depth = line.Right - line.Left, line.Back - line.Front
	local middle = Vector3.new((line.Left + line.Right) / 2, line.Y, (line.Front + line.Back) / 2)
	for index, y in { 3.5, 0.5 } do
		local size = Vector3.new(width + 1.2, 1, depth + 1.2)
		-- The bands are hollow, so the roof shows inside them.
		for _, side in { -1, 1 } do
			local long = middle + Vector3.new(0, y, side * (size.Z / 2 - 0.3))
			local short = middle + Vector3.new(side * (size.X / 2 - 0.3), y, 0)
			local color = colors[index]
			decorate(box(site, "RoofBand", long, Vector3.new(size.X, 1, 0.6), color))
			decorate(box(site, "RoofBand", short, Vector3.new(0.6, 1, size.Z), color))
			if hasNeon then
				local glow = if index == 1 then HOT_PINK else CYAN
				local out = Vector3.new(0, 0, side * 0.45)
				addNeon(site, long + out, Vector3.new(size.X + 0.6, 0.35, 0.35), glow)
				local across = Vector3.new(side * 0.45, 0, 0)
				addNeon(site, short + across, Vector3.new(0.35, 0.35, size.Z + 0.6), glow)
			end
		end
	end
	local board = math.min(width * 0.8, 46)
	for _, side in { -1, 1 } do
		for step = 0, 2 do
			local height = 13 - step * 3
			local x = side * (board / 2 + 1.1 + step * 1.5)
			if math.abs(x) > width / 2 then
				continue
			end
			local color = if step == 1 then colors[2] else colors[1]
			local fin = Vector3.new(middle.X + x, line.Y + height / 2, line.Front + 0.2)
			decorate(box(site, "RoofFin", fin, Vector3.new(1, height, 1.6), color))
			if hasNeon then
				local glow = if step == 1 then CYAN else HOT_PINK
				addNeon(site, fin - Vector3.zAxis * 0.9, Vector3.new(0.3, height, 0.3), glow)
			end
		end
	end
end

-- The name on the roof stands in front of the bands.
local function moveRoofSign(building: Model, frame: CFrame, line: Roofline)
	for _, sign in building:GetChildren() do
		if sign.Name ~= "Sign" or not sign:IsA("BasePart") then
			continue
		end
		local at = frame:ToObjectSpace(sign.CFrame)
		if at.Y > line.Y and math.abs(at.Z - line.Front) < 2 then
			sign.CFrame = frame * (at - Vector3.zAxis * (at.Z - line.Front + 1.25))
		end
	end
end

local function addSconces(site: Site, building: Model, line: Roofline)
	const HEIGHT = 11.5
	for _, column in building:GetChildren() do
		if column.Name ~= "Column" or not column:IsA("BasePart") then
			continue
		end
		local at = site.Frame:PointToObjectSpace(column.Position)
		if math.abs(at.Z - line.Front) > 3 then
			continue
		end
		local front = Vector3.new(at.X, HEIGHT, at.Z - column.Size.Z / 2 - 0.25)
		decorate(box(site, "SconceBack", front, Vector3.new(0.9, 2, 0.4), NAVY))
		local bulb = Vector3.new(0.55, 1.4, 0.5)
		addNeon(site, front - Vector3.zAxis * 0.3, bulb, LAMPLIGHT)
	end
end

local function findGround(point: Vector3): Vector3?
	local hit = workspace:Raycast(point + Vector3.yAxis * 5, Vector3.yAxis * -12)
	return hit and hit.Position
end

local function addPlanters(site: Site, line: Roofline, random: Random)
	const FLOWERS = { "PinkShrub", "Bougainvillea" }
	const SIZE = Vector3.new(10, 3, 4)
	for _, share in { -0.3, 0.3 } do
		local x = (line.Left + line.Right) / 2 + (line.Right - line.Left) * share
		local spot = Vector3.new(x, 0, line.Front - 3.6)
		local ground = findGround(site.Frame * spot)
		if not ground or not WorldStreetscape.isEmpty(ground + Vector3.yAxis * 2, SIZE) then
			continue
		end
		WorldProps.place("PlanterLong", site.Frame.Rotation + ground, site.Model)
		for index, along in { -2.6, 2.6 } do
			local foot = ground + site.Frame.RightVector * along + Vector3.yAxis * 1.9
			local flower = FLOWERS[index]
			local scale = if flower == "Bougainvillea" then 0.42 else 0.6
			WorldPlants.plant(flower, foot, scale, random, site.Model)
		end
	end
end

local function styleGasStation(building: Model, look: GasLook, site: Site)
	const FASCIA = 5
	local canopy = building:FindFirstChild("PumpCanopy") :: BasePart
	local yard = makeSite(canopy.CFrame, site.Model)
	local width, depth = canopy.Size.X + 2, canopy.Size.Z + 2
	local front = -depth / 2
	-- The bottom stays level with the canopy inside it.
	local middle = (FASCIA - canopy.Size.Y) / 2 - 0.1
	addRoundedSlab(yard, Vector3.yAxis * middle, Vector3.new(width, FASCIA, depth), look.Canopy)
	local stripe = Vector3.new(width + 0.3, 0.8, depth + 0.3)
	addRoundedSlab(yard, Vector3.yAxis * (middle - 1.4), stripe, look.Trim)
	addRoundedSlab(yard, Vector3.yAxis * (middle + 2.3), stripe - Vector3.yAxis * 0.4, look.Trim)

	local board = Vector3.new(0, middle + 0.6, front - 0.5)
	local sign = decorate(box(yard, "GasSign", board, Vector3.new(26, 6.4, 0.8), look.Canopy))
	for _, y in { -3.3, 3.3 } do
		local edge = board + Vector3.new(0, y, 0)
		addNeon(yard, edge, Vector3.new(26.4, 0.3, 1), if y > 0 then HOT_PINK else CYAN)
	end
	local gui = addSurface(sign, Enum.NormalId.Front)
	addText(gui, building.Name, look.Text, UDim2.fromScale(0.72, 0.9), UDim2.fromScale(0.02, 0.05))
	addSunsetLogo(gui, UDim2.fromScale(0.86, 0.5), UDim2.fromScale(0.86, 0.86))

	const LAMPS_ACROSS, LAMPS_DEEP = 4, 3
	for across = 1, LAMPS_ACROSS do
		for deep = 1, LAMPS_DEEP do
			local x = ((across - 0.5) / LAMPS_ACROSS - 0.5) * width
			local z = ((deep - 0.5) / LAMPS_DEEP - 0.5) * depth
			local at = Vector3.new(x, -canopy.Size.Y / 2 - 0.25, z)
			decorate(cylinder(yard, "CanopyLamp", at, 0.2, 2.6, WHITE, Enum.Material.Neon))
		end
	end
	for _, part in building:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		if part.Name == "CanopyLight" then
			part.Color = WHITE
			part.Material = Enum.Material.SmoothPlastic
		elseif part.Name == "Pump" then
			part.Color = WHITE
			local pump = makeSite(part.CFrame, site.Model)
			local size = part.Size + Vector3.new(0.15, 0, 0.15)
			local base = Vector3.new(size.X, 1.6, size.Z)
			decorate(box(pump, "PumpBase", Vector3.yAxis * -2.2, base, look.Trim))
			local hose = Vector3.new(size.X / 2 + 0.1, -0.4, 1)
			decorate(box(pump, "PumpHose", hose, Vector3.new(0.25, 3, 0.25), NAVY))
			decorate(box(pump, "PumpHose", -hose, Vector3.new(0.25, 3, 0.25), NAVY))
		elseif part.Name == "PumpTop" then
			part.Color = if look.Canopy == WHITE then look.Trim else look.Canopy
		elseif part.Name == "CanopyPost" then
			part.Color = CREAM
			local post = makeSite(part.CFrame, site.Model)
			local foot = Vector3.new(1.9, 3.4, 1.9)
			decorate(
				box(post, "PostFoot", Vector3.yAxis * (1.7 - part.Size.Y / 2), foot, look.Trim)
			)
			decorate(
				box(post, "PostRing", Vector3.yAxis * 4, Vector3.new(1.7, 0.8, 1.7), look.Trim)
			)
		elseif part.Name == "Bollard" and part.Size.X < 4 then
			local isByPumps = (canopy.Position - part.Position).Magnitude < 30
			part.Color = if isByPumps then look.Trim else part.Color
		elseif part.Name == "RoofWall" then
			part.Color = look.Canopy
		elseif part.Name == "Header" or part.Name == "Column" then
			part.Color = CREAM
		end
	end
end

-- Strings of little flags between a used-car lot's poles.
local function addBunting(building: Model, site: Site)
	const PENNANTS, SAG, HEIGHT = 20, 3, 9
	const COLORS = { RED, WHITE, TEAL, PINK }
	local poles = {}
	for _, part in building:GetChildren() do
		if part.Name == "FlagPole" and part:IsA("BasePart") then
			table.insert(poles, part.Position + Vector3.yAxis * HEIGHT)
		end
	end
	if #poles ~= 2 then
		return
	end
	local along = poles[2] - poles[1]
	for index = 0, PENNANTS do
		local share = index / PENNANTS
		local hang = -SAG * 4 * share * (1 - share)
		local at = poles[1] + along * share + Vector3.yAxis * hang
		local flag = makeSite(CFrame.lookAlong(at, along:Cross(Vector3.yAxis)), site.Model)
		local color = COLORS[index % #COLORS + 1]
		local cord = Vector3.new(along.Magnitude / PENNANTS, 0.12, 0.12)
		decorate(box(flag, "BuntingCord", Vector3.zero, cord, WHITE))
		-- Two right triangles back to back make one that points down.
		for _, side in { -1, 1 } do
			local half = Instance.new("WedgePart")
			half.Name = "Pennant"
			half.Anchored = true
			half.Color = color
			half.Material = Enum.Material.Fabric
			half.Size = Vector3.new(0.1, 1.8, 0.7)
			half.CFrame = flag.Frame
				* CFrame.new(side * 0.35, -0.95, 0)
				* CFrame.Angles(0, side * math.pi / 2, 0)
				* CFrame.Angles(math.pi, 0, 0)
			half.Parent = flag.Model
			decorate(half)
		end
	end
end

local function styleBuilding(building: Model, index: number, random: Random)
	local frame = building:GetAttribute("RoomFrame")
	local use = building:GetAttribute("BuildingUse")
	if typeof(frame) ~= "CFrame" or typeof(use) ~= "string" then
		return
	end
	local site = makeSite(frame, getFolder(building))
	local line = getRoofline(building, frame)
	local gasLook = GAS_LOOKS[building.Name]
	if gasLook then
		styleGasStation(building, gasLook, site)
	end
	if line then
		local colors = if gasLook
			then { gasLook.Trim, gasLook.Canopy }
			else ROOF_TRIMS[index % #ROOF_TRIMS + 1]
		trimRoof(site, line, colors, NEON_USES[use] == true)
		moveRoofSign(building, frame, line)
		addSconces(site, building, line)
		addPlanters(site, line, random)
	end
	if use == "Dealership" then
		addBunting(building, site)
	end
end

local function hangBanner(lamp: Model, parent: Instance)
	const SIZE = Vector3.new(0.15, 6.5, 2.8)
	local pivot = lamp:GetPivot()
	local post = makeSite(pivot, parent)
	local center = Vector3.new(0, 12, 2)
	for _, y in { -3.3, 3.3 } do
		local arm = center + Vector3.new(0, y, -0.4)
		decorate(box(post, "BannerArm", arm, Vector3.new(0.15, 0.15, 3.4), NAVY))
	end
	local banner = decorate(box(post, "Banner", center, SIZE, PINK))
	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		local gui = addSurface(banner, face)
		local sky = Instance.new("Frame")
		sky.BackgroundColor3 = Color3.new(1, 1, 1)
		sky.BorderSizePixel = 0
		sky.Size = UDim2.fromScale(1, 1)
		local gradient = Instance.new("UIGradient")
		gradient.Color = SUNSET
		gradient.Rotation = 90
		gradient.Parent = sky
		addText(sky, "🌴", WHITE, UDim2.fromScale(0.9, 0.5), UDim2.fromScale(0.05, 0.3))
		addText(sky, "Solmare Bay", WHITE, UDim2.fromScale(0.9, 0.2), UDim2.fromScale(0.05, 0.78))
		sky.Parent = gui
	end
end

--[[
	Run it after everything is built.
]]
function Module.buildAsync(root: Instance)
	local random = Random.new(SEED)
	local districts = root:FindFirstChild("Districts") :: Instance
	local shops = districts:FindFirstChild("CommercialDistrict") :: Instance
	for index, building in shops:GetChildren() do
		if building:IsA("Model") then
			styleBuilding(building, index, random)
			task.wait()
		end
	end

	local index = 0
	for _, building in districts:GetDescendants() do
		if not building:IsA("Model") or not building:FindFirstChild("Awning") then
			continue
		end
		index += 1
		-- The shops' folders are fresh from the loop above.
		local folder = if building.Parent == shops
			then building:FindFirstChild(FOLDER) or getFolder(building)
			else getFolder(building)
		for _, awning in building:GetChildren() do
			if awning.Name == "Awning" and awning:IsA("Part") then
				stripeAwning(awning, AWNINGS[index % #AWNINGS + 1], folder)
			end
		end
	end

	for _, name in BANNER_DISTRICTS do
		local streets = (districts:FindFirstChild(name) :: Instance):FindFirstChild("Streetscape")
		if not streets then
			continue
		end
		local banners = getFolder(streets)
		local count = 0
		for _, lamp in streets:GetChildren() do
			if lamp.Name == "StreetLamp" and lamp:IsA("Model") then
				count += 1
				if count % BANNER_EVERY == 0 then
					hangBanner(lamp, banners)
				end
			end
		end
	end
end

return Module

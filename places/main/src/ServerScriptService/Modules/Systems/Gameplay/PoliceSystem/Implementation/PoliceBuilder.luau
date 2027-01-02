--!strict

-- Makes officers and their cruisers.

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")

const PoliceCatalog = require("./PoliceCatalog")
const VehicleServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/SystemPackage/VehicleServerService"
)

export type Officer = {
	Model: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Tracks: { [string]: AnimationTrack },
}

const DARK, WHITE = Color3.fromRGB(22, 24, 30), Color3.fromRGB(240, 242, 245)
const SHIRT, PANTS = Color3.fromRGB(28, 38, 66), Color3.fromRGB(20, 24, 36)
const SKINS = {
	Color3.fromRGB(204, 142, 105),
	Color3.fromRGB(124, 92, 70),
	Color3.fromRGB(234, 184, 146),
	Color3.fromRGB(86, 66, 54),
}
-- Roblox's own free police clothes.
const CAPS = { "1028793", "2506789240" }
const TSHIRT, BELT, BADGE, GLASSES = 1028899, "10648358025", "12272137921", "14202512139"

local Module = {}

local random = Random.new()

function Module.createOfficerAsync(frame: CFrame): Officer
	local description = Instance.new("HumanoidDescription")
	local skin = SKINS[random:NextInteger(1, #SKINS)]
	description.HatAccessory = CAPS[random:NextInteger(1, #CAPS)]
	description.WaistAccessory = BELT
	description.FrontAccessory = BADGE
	description.FaceAccessory = if random:NextNumber() < 0.4 then GLASSES else ""
	description.GraphicTShirt = TSHIRT
	description.HeadColor = skin
	description.TorsoColor = SHIRT
	description.LeftArmColor, description.RightArmColor = SHIRT, SHIRT
	description.LeftLegColor, description.RightLegColor = PANTS, PANTS
	local model = Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	model.Name = "Officer"
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.WalkSpeed = PoliceCatalog.OfficerSpeed
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	model:PivotTo(frame)
	model.Parent = workspace
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	local tracks = {} :: { [string]: AnimationTrack }
	for name, id in PoliceCatalog.Animations :: { [string]: string } do
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		local track = (animator :: Animator):LoadAnimation(animation)
		track.Looped = true
		tracks[name] = track
	end
	return {
		Model = model,
		Humanoid = humanoid,
		Root = model.PrimaryPart :: BasePart,
		Tracks = tracks,
	}
end

-- Plays only this one of the officer's animations.
function Module.animate(officer: Officer, name: string)
	for trackName, track in officer.Tracks do
		if trackName == name and not track.IsPlaying then
			track:Play(0.15)
		elseif trackName ~= name and track.IsPlaying then
			track:Stop(0.15)
		end
	end
end

-- Parts are for what the truck's model lacks: its light bar and the word on its doors.
local function addPart(model: Model, name: string, size: Vector3, offset: CFrame): Part
	local chassis = model:FindFirstChild("Chassis") :: BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = model:GetPivot() * offset
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Color = DARK
	part.Material = Enum.Material.SmoothPlastic
	local joint = Instance.new("WeldConstraint")
	joint.Part0, joint.Part1 = chassis, part
	joint.Parent = part
	part.Parent = model
	return part
end

function Module.createCruiser(frame: CFrame): Model?
	local model = VehicleServerService:Spawn(PoliceCatalog.Cruiser, frame, { Paint = DARK })
	if not model then
		return nil
	end
	model.Name = "PoliceCruiser"
	local roof = model:FindFirstChild("roof", true)
	local doors = {} :: { BasePart }
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and string.find(part.Name, "_door$") then
			part.Color = WHITE
			table.insert(doors, part)
		end
	end
	local pivot = model:GetPivot()
	local top = Vector3.new(0, 6.4, 0)
	if roof and roof:IsA("BasePart") then
		top = pivot:PointToObjectSpace(roof.Position) + Vector3.yAxis * roof.Size.Y / 2
	end
	addPart(model, "LightBar", Vector3.new(4, 0.2, 0.9), CFrame.new(top + Vector3.yAxis * 0.1))
	for side, color in { [-1] = Color3.fromRGB(255, 40, 50), [1] = Color3.fromRGB(40, 110, 255) } do
		local offset = CFrame.new(top + Vector3.new(side, 0.45, 0))
		local lamp = addPart(
			model,
			if side < 0 then "RedLamp" else "BlueLamp",
			Vector3.new(1.8, 0.5, 0.8),
			offset
		)
		lamp.Color = color
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 22
		light.Brightness = 2.5
		light.Enabled = false
		light.Parent = lamp
		-- Across both doors on this side.
		local low, high, height, reach = math.huge, -math.huge, 0, 0
		for _, door in doors do
			local place = pivot:PointToObjectSpace(door.Position)
			if place.X * side > 0 then
				low = math.min(low, place.Z)
				high = math.max(high, place.Z)
				height = place.Y
				reach = math.max(reach, math.abs(place.X) + door.Size.X / 2)
			end
		end
		if reach == 0 then
			continue
		end
		local sign = addPart(
			model,
			"Lettering",
			Vector3.new(5, 1, 0.05),
			CFrame.new(side * (reach + 0.03), height - 0.3, (low + high) / 2)
				* CFrame.Angles(0, side * math.pi / 2, 0)
		)
		sign.Transparency = 1
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Back
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.Parent = sign
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = "POLICE"
		label.TextScaled = true
		label.Font = Enum.Font.GothamBlack
		label.TextColor3 = DARK
		label.Parent = gui
	end
	local siren = Instance.new("Sound")
	siren.Name = "Siren"
	siren.SoundId = PoliceCatalog.SirenSound
	siren.Looped = true
	siren.Volume = 0.3
	siren.RollOffMaxDistance = 260
	siren.Parent = model:FindFirstChild("Chassis")
	CollectionService:AddTag(model, "PoliceCruiser")
	return model
end

-- Turns the lights and the sound on or off. Clients make the lights flash.
function Module.setSiren(cruiser: Model, hasLights: boolean, hasSound: boolean)
	cruiser:SetAttribute("HasLights", hasLights)
	local siren = cruiser:FindFirstChild("Siren", true) :: Sound
	siren.Playing = hasSound
end

return Module

--!strict

--[[
	Makes the things jobs put in the world: what people carry, passengers, and the
	spots where work is done.
]]

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")
const ServerScriptService = game:GetService("ServerScriptService")

-- Clients hold the arms of characters with this tag out in front.
const CARRYING_TAG = "CarryingWork"
const MARKER_TAG = "JobMarker"
const CARRIED_NAME = "CarriedWork"
const CARRIED = {
	Crate = { Model = "CargoCrate", Scale = 0.65 },
	Groceries = { Model = "BoxOpenB", Scale = 0.65 },
	Loot = { Model = "TrashBagB", Scale = 0.7 },
	Mail = { Model = "BoxFlat", Scale = 0.7 },
	Meal = { Model = "BoxFlat", Scale = 0.8 },
	Parcel = { Model = "BoxSmall", Scale = 0.8 },
	Parts = { Model = "BoxOpenA", Scale = 0.65 },
	Trash = { Model = "TrashBagB", Scale = 0.8 },
} :: { [string]: { Model: string, Scale: number }? }
-- Roblox's own free clothes and hair.
const LOOKS = {
	{
		Shirt = 855777286,
		Pants = 855782781,
		Hair = "376548738",
		Skin = Color3.fromRGB(204, 142, 105),
	},
	{
		Shirt = 607785314,
		Pants = 398633812,
		Hair = "376524487",
		Skin = Color3.fromRGB(124, 92, 70),
	},
	{
		Shirt = 382537569,
		Pants = 382537085,
		Hair = "62234425",
		Skin = Color3.fromRGB(234, 184, 146),
	},
	{ Shirt = 144076358, Pants = 144076760, Hair = "63690008", Skin = Color3.fromRGB(86, 66, 54) },
}

local Module = {}

local function getTemplate(name: string): Model?
	-- The model files stay out of the public repository, so a fresh clone has none.
	const mapTools = ServerScriptService:FindFirstChild("MapTools")
	const props = mapTools and mapTools:FindFirstChild("Props")
	return props and props:FindFirstChild(name) :: Model?
end

-- A model that stands in the world, or nil when its file is missing.
function Module.create(name: string, frame: CFrame): Model?
	const template = getTemplate(name)
	if not template then
		return nil
	end
	const model = template:Clone()
	model:PivotTo(frame)
	model.Parent = workspace
	return model
end

-- From under the hood of a car.
function Module.addSmoke(car: Model)
	const attachment = Instance.new("Attachment")
	attachment.Parent = car:FindFirstChildWhichIsA("BasePart", true)
	attachment.WorldCFrame = car:GetPivot() * CFrame.new(0, 3, -car:GetExtentsSize().Z / 3)
	const smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(110, 110, 110))
	smoke.Size = NumberSequence.new(1, 4)
	smoke.Transparency = NumberSequence.new(0.3, 1)
	smoke.Lifetime = NumberRange.new(1.5, 2.5)
	smoke.Speed = NumberRange.new(2, 4)
	smoke.Rate = 14
	smoke.Parent = attachment
end

-- No rod was among the city's models, so this one is three thin parts.
local function createRod(): Model
	const rod = Instance.new("Model")
	local function add(name: string, size: Vector3, offset: CFrame, color: Color3)
		const part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = offset
		part.Color = color
		part.Material = Enum.Material.SmoothPlastic
		part.Parent = rod
	end
	const lean = CFrame.Angles(math.rad(-50), 0, 0)
	add("Grip", Vector3.new(0.22, 1.6, 0.22), lean, Color3.fromRGB(38, 42, 48))
	add("Pole", Vector3.new(0.1, 6, 0.1), lean * CFrame.new(0, 3.8, 0), Color3.fromRGB(150, 92, 48))
	const tip = (lean * CFrame.new(0, 6.8, 0)).Position
	add(
		"Line",
		Vector3.new(0.03, 7, 0.03),
		CFrame.new(tip - Vector3.yAxis * 3.5),
		Color3.new(1, 1, 1)
	)
	return rod
end

function Module.stopCarrying(character: Model)
	CollectionService:RemoveTag(character, CARRYING_TAG)
	const carried = character:FindFirstChild(CARRIED_NAME)
	if carried then
		carried:Destroy()
	end
end

-- Puts something in front of the character, as if held in both arms.
function Module.carry(character: Model, name: string)
	Module.stopCarrying(character)
	const torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if not torso or not torso:IsA("BasePart") then
		return
	end
	const look = CARRIED[name]
	local model: Model
	if look then
		const template = getTemplate(look.Model)
		if not template then
			return
		end
		model = template:Clone()
		model:ScaleTo(look.Scale)
	else
		model = createRod()
	end
	model.Name = CARRIED_NAME
	const frame, size = model:GetBoundingBox()
	const reach = if look then size.Z / 2 + 0.7 else 4
	const hold = torso.CFrame * CFrame.new(0, if look then -0.3 else -0.5, -reach)
	const move = hold * frame:Inverse()
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CFrame = move * part.CFrame
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			const weld = Instance.new("WeldConstraint")
			weld.Part0 = torso
			weld.Part1 = part
			weld.Parent = part
		end
	end
	model.Parent = character
	CollectionService:AddTag(character, CARRYING_TAG)
end

-- Someone to drive around, standing still at a place.
function Module.createPersonAsync(name: string, look: number, position: Vector3): Model
	const outfit = LOOKS[look]
	const description = Instance.new("HumanoidDescription")
	description.Shirt = outfit.Shirt
	description.Pants = outfit.Pants
	description.HairAccessory = outfit.Hair
	description.HeadColor = outfit.Skin
	description.TorsoColor = outfit.Skin
	description.LeftArmColor = outfit.Skin
	description.RightArmColor = outfit.Skin
	description.LeftLegColor = outfit.Skin
	description.RightLegColor = outfit.Skin
	const person = Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	person.Name = name
	const root = person.PrimaryPart :: BasePart
	root.Anchored = true
	person:PivotTo(CFrame.new(position))
	return person
end

-- Where the next step is done. Only its player can see it or use it.
function Module.createMarker(
	player: Player,
	position: Vector3,
	action: string,
	place: string
): BasePart
	const marker = Instance.new("Part")
	marker.Name = "JobMarker"
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker.Transparency = 1
	marker.Size = Vector3.one
	marker.Position = position
	marker:SetAttribute("Interaction", "JobSpot")
	marker:SetAttribute("ActionText", action)
	marker:SetAttribute("ObjectText", place)
	marker:SetAttribute("JobOwner", player.UserId)
	marker.Parent = workspace
	CollectionService:AddTag(marker, MARKER_TAG)
	CollectionService:AddTag(marker, "Interactable")
	return marker
end

return Module

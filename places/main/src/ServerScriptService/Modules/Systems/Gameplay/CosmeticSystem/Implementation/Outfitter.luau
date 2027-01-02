--!strict

--[[
	Puts a look on a character, over the player's own avatar. The server dresses characters
	with it, and the client its preview.
]]

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const CosmeticCatalog = require("./CosmeticCatalog")
const CosmeticTypes = require("../SystemPackage/CosmeticTypes")

const PROP_NAME = "CosmeticProp"
-- What each slot takes off the avatar. Classic clothes would show through new ones.
const REPLACED: {
	[string]: { Types: { Enum.AccessoryType }, Classic: { string }? },
} = {
	Hair = { Types = { Enum.AccessoryType.Hair } },
	Hat = { Types = { Enum.AccessoryType.Hat } },
	Face = { Types = { Enum.AccessoryType.Face } },
	Neck = { Types = { Enum.AccessoryType.Neck } },
	Top = {
		Types = {
			Enum.AccessoryType.TShirt,
			Enum.AccessoryType.Shirt,
			Enum.AccessoryType.Sweater,
			Enum.AccessoryType.Jacket,
		},
		Classic = { "Shirt", "GraphicTShirt" },
	},
	Jacket = { Types = { Enum.AccessoryType.Jacket } },
	Bottom = {
		Types = {
			Enum.AccessoryType.Pants,
			Enum.AccessoryType.Shorts,
			Enum.AccessoryType.DressSkirt,
		},
		Classic = { "Pants" },
	},
	Shoes = { Types = { Enum.AccessoryType.LeftShoe, Enum.AccessoryType.RightShoe } },
}
-- From the skin out.
const LAYERS: { CosmeticTypes.Slot } =
	{ "Shoes", "Bottom", "Top", "Jacket", "Hair", "Hat", "Face", "Neck" }
const IS_LAYERED = {
	[Enum.AccessoryType.Hat] = false,
	[Enum.AccessoryType.Face] = false,
	[Enum.AccessoryType.Neck] = false,
} :: { [Enum.AccessoryType]: boolean? }

local Module = {}

-- What the avatar wears with this look over it.
function Module.compose(own: HumanoidDescription, look: CosmeticTypes.Look): HumanoidDescription
	local description = own:Clone()
	local removed = {} :: { [Enum.AccessoryType]: boolean? }
	for slot in look do
		local replaced = REPLACED[slot]
		for _, accessoryType in replaced.Types do
			removed[accessoryType] = true
		end
		for _, property in replaced.Classic or {} :: { string } do
			(description :: any)[property] = 0
		end
	end
	local accessories, highest = {}, 0
	for _, accessory in own:GetAccessories(true) do
		if not removed[accessory.AccessoryType] then
			table.insert(accessories, accessory)
			highest = math.max(highest, accessory.Order or 0)
		end
	end
	for _, slot in LAYERS do
		local cosmetic = look[slot] and CosmeticCatalog.Cosmetics[look[slot]]
		local assets: { CosmeticCatalog.Asset } = if cosmetic then cosmetic.Assets else {}
		for _, asset in assets do
			highest += 1
			local isLayered = IS_LAYERED[asset.Type] ~= false
			table.insert(
				accessories,
				{
					AssetId = asset.Id,
					AccessoryType = asset.Type,
					IsLayered = isLayered,
					Order = if isLayered then highest else nil,
				} :: any
			)
		end
	end
	description:SetAccessories(accessories, true)
	return description
end

local function addProp(character: Model, id: string)
	local props = ReplicatedStorage:FindFirstChild("CosmeticProps")
	-- A fresh clone of the repository has no models.
	local template = props and props:FindFirstChild(id)
	local head = character:FindFirstChild("Head")
	local top = head and head:FindFirstChild("HatAttachment")
	if not template or not head or not head:IsA("BasePart") then
		return
	end
	local prop = template:Clone() :: Model
	prop.Name = PROP_NAME
	local offset = if top and top:IsA("Attachment")
		then top.CFrame
		else CFrame.new(0, head.Size.Y / 2, 0)
	prop:PivotTo(head.CFrame * offset)
	for _, part in prop:GetDescendants() do
		if part:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = head, part
			weld.Parent = part
		end
	end
	prop.Parent = character
end

local function tint(character: Model, accessoryType: Enum.AccessoryType, color: Color3)
	for _, accessory in character:GetChildren() do
		if not accessory:IsA("Accessory") or accessory.AccessoryType ~= accessoryType then
			continue
		end
		for _, surface in accessory:GetDescendants() do
			if surface:IsA("SurfaceAppearance") then
				surface.Color = color
			end
		end
	end
end

-- Adds what a description can't hold: the city's colors and models.
function Module.finish(character: Model, look: CosmeticTypes.Look)
	for _, child in character:GetChildren() do
		if child.Name == PROP_NAME then
			child:Destroy()
		end
	end
	for _, id in look do
		local cosmetic = CosmeticCatalog.Cosmetics[id]
		if cosmetic and cosmetic.Prop then
			addProp(character, id)
		end
		if cosmetic and cosmetic.Tint then
			for _, asset in cosmetic.Assets do
				tint(character, asset.Type, cosmetic.Tint)
			end
		end
	end
end

return Module

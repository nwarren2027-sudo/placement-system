--!strict

const Players = game:GetService("Players")

const InventoryServerService = require("../SystemPackage/InventoryServerService")
const ItemCatalog = require("./ItemCatalog")
const ItemModels = require("./ItemModels")

const SHOWN_NAME = "EquippedItem"
const BACK_OFFSET = CFrame.new(0, 0.05, 0.75)

local Module = {}

local equippedByPlayer = {} :: { [Player]: { [string]: string? }? }

local function addLight(tool: Tool, handle: Part)
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Angle = 60
	light.Range = 50
	light.Brightness = 4
	light.Parent = handle
	tool.Activated:Connect(function()
		light.Enabled = not light.Enabled
	end)
end

-- A Tool makes Roblox hold the arm out, and shows it to everyone.
local function showInHands(id: string, character: Model)
	local look = (ItemCatalog.Items[id] :: ItemCatalog.Item).Look
	local tool = Instance.new("Tool")
	tool.Name = SHOWN_NAME
	tool.CanBeDropped = false
	tool.Grip = look.Hold or CFrame.identity
	local handle = ItemModels.create(id)
	handle.Name = "Handle"
	handle.Parent = tool
	if look.HasLight then
		addLight(tool, handle)
	end
	tool.Parent = character
end

local function showOnBack(id: string, character: Model)
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if not torso or not torso:IsA("BasePart") then
		return
	end
	local look = (ItemCatalog.Items[id] :: ItemCatalog.Item).Look
	local part = ItemModels.create(id)
	part.Name = SHOWN_NAME
	part.CFrame = torso.CFrame * BACK_OFFSET * (look.Hold or CFrame.identity)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = torso
	weld.Part1 = part
	weld.Parent = part
	part.Parent = character
end

const SHOW = { Hands = showInHands, Back = showOnBack } :: {
	[string]: (id: string, character: Model) -> (),
}

local function showEquipment(player: Player)
	local character = player.Character
	if not character then
		return
	end
	for _, child in character:GetChildren() do
		if child.Name == SHOWN_NAME then
			child:Destroy()
		end
	end
	for slot, show in SHOW do
		local equipped = equippedByPlayer[player]
		local id = equipped and equipped[slot]
		if id and ItemCatalog.Items[id] then
			show(id, character)
		end
	end
end

function Module:Init()
	InventoryServerService:ObserveEquipment(function(player, equipped)
		equippedByPlayer[player] = equipped
		showEquipment(player)
	end)
	local function onPlayerAdded(player: Player)
		-- The avatar's final size and outfit are in place only once its appearance has loaded.
		player.CharacterAppearanceLoaded:Connect(function()
			showEquipment(player)
		end)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		equippedByPlayer[player] = nil
	end)
end

return Module

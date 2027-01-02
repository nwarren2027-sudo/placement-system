--!strict

-- What the player can hold, in up to five slots at the bottom of the screen.

const UserInputService = game:GetService("UserInputService")

const HudClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/HudClientService"
)
const InventoryClientService = require("../SystemPackage/InventoryClientService")
const ItemCatalog = require("./ItemCatalog")
const ItemModels = require("./ItemModels")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const SLOTS = 5
const SIZE, GAP = 48, 6
const WIDTH = SLOTS * SIZE + (SLOTS - 1) * GAP
const KEYS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
} :: { [Enum.KeyCode]: number? }

local Module = {}

local slots = {} :: { [number]: string? }

local function getHeld(): string?
	return InventoryClientService:GetInventory().Equipped.Hands
end

-- Items keep their slot while they are in the bag, and new ones fill the gaps.
local function fillSlots()
	local inventory = InventoryClientService:GetInventory()
	local waiting = {}
	for id, item in ItemCatalog.Items :: { [string]: ItemCatalog.Item } do
		if item.EquipSlot == "Hands" and inventory.Items[id] then
			table.insert(waiting, id)
		end
	end
	table.sort(waiting, function(first, second)
		local firstItem = ItemCatalog.Items[first] :: ItemCatalog.Item
		local secondItem = ItemCatalog.Items[second] :: ItemCatalog.Item
		if firstItem.IsGear ~= secondItem.IsGear then
			return firstItem.IsGear == true
		end
		return first < second
	end)
	for index = 1, SLOTS do
		local found = table.find(waiting, slots[index] or "")
		if found then
			table.remove(waiting, found)
		else
			slots[index] = nil
		end
	end
	for index = 1, SLOTS do
		slots[index] = slots[index] or table.remove(waiting, 1)
	end
	-- Something held from the bag always shows.
	local held = getHeld()
	if held and table.find(waiting, held) then
		slots[SLOTS] = held
	end
end

local function press(index: number)
	local id = slots[index]
	if id then
		InventoryClientService:Request(if id == getHeld() then "Unequip" else "Equip", id, 1)
	end
end

-- For a controller: the next slot with something in it, and empty hands after the last.
local function pressNext()
	local held, current = getHeld(), 0
	for index = 1, SLOTS do
		if held and slots[index] == held then
			current = index
		end
	end
	for index = current + 1, SLOTS do
		if slots[index] then
			press(index)
			return
		end
	end
	press(current)
end

-- Roblox keeps the number keys for its own tool bar, so they can't be bound as actions.
local function onInputBegan(input: InputObject)
	if Panel.isAnyOpen() or UserInputService:GetFocusedTextBox() then
		return
	end
	local index = KEYS[input.KeyCode]
	if index then
		press(index)
	elseif input.KeyCode == Enum.KeyCode.ButtonR1 then
		pressNext()
	end
end

function Module:Init()
	local cluster = HudClientService:CreateCluster(
		"Hotbar",
		Vector2.new(1, 1),
		Vector2.new(WIDTH, SIZE),
		nil,
		-- Between the thumbstick and the buttons around Jump.
		{ Corner = Vector2.new(0.5, 1), Offset = Vector2.new(20, 0) }
	)
	Panel.create("UIListLayout", {
		Padding = UDim.new(0, GAP),
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, cluster)
	local tiles = {} :: { TextButton }
	for index = 1, SLOTS do
		local tile = Panel.createButton("", UDim2.fromOffset(SIZE, SIZE), cluster)
		tile.LayoutOrder = index
		tile.BackgroundColor3 = Panel.PanelColor
		tile.BackgroundTransparency = 0.12
		tile.Activated:Connect(function()
			press(index)
		end)
		tiles[index] = tile
	end
	UserInputService.InputBegan:Connect(onInputBegan)

	local function render()
		fillSlots()
		local held = getHeld()
		local hasKeys = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		for index, tile in tiles do
			local id = slots[index]
			for _, child in tile:GetChildren() do
				if child:IsA("ViewportFrame") or child:IsA("TextLabel") then
					child:Destroy()
				end
			end
			tile.Visible = id ~= nil
			if not id then
				continue
			end
			local stroke = tile:FindFirstChildOfClass("UIStroke") :: UIStroke
			stroke.Color = if id == held then Panel.AccentColor else Panel.BorderColor
			stroke.Thickness = if id == held then 2 else 1
			ItemModels.createView(id, UDim2.fromScale(1, 1), tile)
			if hasKeys then
				Panel.createLabel({
					Text = tostring(index),
					Position = UDim2.fromOffset(4, 1),
					Size = UDim2.fromOffset(14, 16),
					TextSize = 13,
					Font = Panel.BoldFont,
				}, tile)
			end
		end
	end
	InventoryClientService:ObserveChanged(render)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(render)
end

return Module

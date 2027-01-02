--!strict

const ContextActionService = game:GetService("ContextActionService")
const GuiService = game:GetService("GuiService")
const Players = game:GetService("Players")
const StarterGui = game:GetService("StarterGui")
const UserInputService = game:GetService("UserInputService")

const InventoryClientService = require("../SystemPackage/InventoryClientService")
const InventoryRules = require("../SystemPackage/InventoryRules")
const ItemCatalog = require("./ItemCatalog")
const ItemModels = require("./ItemModels")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const PANEL_SIZE = Vector2.new(620, 364)
const WHITE = Color3.new(1, 1, 1)
-- Keep below the server's GIVE_DISTANCE, so a name that is offered can be given to.
const GIVE_DISTANCE = 10
const WATCH_SECONDS = 0.3

local Module = {}

local isShowingStorage = false
local isAtStorage = false
local selectedId = nil :: string?
local isAll = false
local receiver = nil :: Player?

local function findReceiver(): Player?
	local character = Players.LocalPlayer.Character
	local nearest, nearestDistance = nil :: Player?, GIVE_DISTANCE
	for _, player in Players:GetPlayers() do
		if player ~= Players.LocalPlayer and player.Character and character then
			local offset = player.Character:GetPivot().Position - character:GetPivot().Position
			if offset.Magnitude < nearestDistance then
				nearest, nearestDistance = player, offset.Magnitude
			end
		end
	end
	return nearest
end

local function buildAsync()
	local panel = Panel.newAsync("Inventory", PANEL_SIZE)
	local root = panel.Root
	-- shortcut: a plain button, until the HUD in Build 22 places it with the others.
	local bagButton = Panel.createButton("Bag", UDim2.fromOffset(60, 52), panel.Gui)
	bagButton.AnchorPoint = Vector2.new(1, 0.5)
	bagButton.Position = UDim2.new(1, -10, 0.5, 0)
	bagButton.BackgroundColor3 = Panel.PanelColor
	bagButton.BackgroundTransparency = 0.2

	local bagTab = Panel.createButton("", UDim2.fromOffset(150, 44), root)
	bagTab.Position = UDim2.fromOffset(12, 8)
	local storageTab = Panel.createButton("", UDim2.fromOffset(170, 44), root)
	storageTab.Position = UDim2.fromOffset(170, 8)
	local grid =
		Panel.createList(UDim2.fromOffset(12, 62), UDim2.fromOffset(388, PANEL_SIZE.Y - 74), root)
	Panel.create("UIGridLayout", {
		CellSize = UDim2.fromOffset(88, 88),
		CellPadding = UDim2.fromOffset(7, 7),
		SortOrder = Enum.SortOrder.Name,
	}, grid)
	Panel.create("UIPadding", {
		PaddingTop = UDim.new(0, 3),
		PaddingLeft = UDim.new(0, 3),
	}, grid)
	local emptyLabel = Panel.createLabel({
		Text = "Nothing here yet.",
		Position = UDim2.fromOffset(12, 62),
		Size = UDim2.fromOffset(388, 120),
	}, root)

	local details = Panel.create("Frame", {
		Position = UDim2.fromOffset(410, 62),
		Size = UDim2.fromOffset(198, PANEL_SIZE.Y - 74),
		BackgroundTransparency = 1,
	}, root)
	Panel.create("UIListLayout", {
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, details)
	local nameLabel = Panel.createLabel({
		Size = UDim2.new(1, 0, 0, 22),
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, details)
	local descriptionLabel = Panel.createLabel({
		Size = UDim2.new(1, 0, 0, 36),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, details)
	local rowSize = UDim2.new(1, 0, 0, 40)
	local amountButton = Panel.createButton("", rowSize, details)
	amountButton.BackgroundColor3 = Panel.TileColor
	local moveButton = Panel.createButton("", rowSize, details)
	local equipButton = Panel.createButton("", rowSize, details)
	local giveButton = Panel.createButton("", rowSize, details)
	local dropButton = Panel.createButton("Drop", rowSize, details)

	local function getShownItems(): { [string]: number? }
		local inventory = InventoryClientService:GetInventory()
		return if isShowingStorage then inventory.Storage else inventory.Items
	end

	local render: () -> ()

	local function renderTiles()
		local hadFocus = GuiService.SelectedObject
			and GuiService.SelectedObject:IsDescendantOf(grid)
		for _, child in grid:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		local equipped = InventoryClientService:GetInventory().Equipped
		for id, amount in getShownItems() do
			local item = ItemCatalog.Items[id]
			if not item then
				continue
			end
			local isSelected = id == selectedId
			local tile = Panel.createButton("", UDim2.new(), grid)
			tile.Name = item.Name
			tile.BackgroundColor3 = Panel.TileColor
			if isSelected then
				Panel.create("UIStroke", {
					Color = WHITE,
					Thickness = 2,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}, tile)
			end
			ItemModels.createView(id, UDim2.new(1, 0, 1, -18), tile)
			Panel.createLabel({
				Text = item.Name,
				Size = UDim2.new(1, -4, 0, 18),
				Position = UDim2.new(0, 2, 1, -20),
				TextSize = 13,
				TextWrapped = false,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}, tile)
			Panel.createLabel({
				Text = `x{amount}`,
				Size = UDim2.fromOffset(44, 18),
				Position = UDim2.new(1, -48, 0, 3),
				TextXAlignment = Enum.TextXAlignment.Right,
				TextStrokeTransparency = 0.4,
			}, tile)
			if not isShowingStorage and item.EquipSlot and equipped[item.EquipSlot] == id then
				Panel.createLabel({
					Text = "On",
					Size = UDim2.fromOffset(28, 18),
					Position = UDim2.fromOffset(4, 3),
					BackgroundTransparency = 0,
					BackgroundColor3 = Panel.AccentColor,
					TextSize = 13,
				}, tile)
			end
			tile.Activated:Connect(function()
				selectedId = id
				isAll = false
				render()
			end)
			if hadFocus and isSelected then
				GuiService.SelectedObject = tile
			end
		end
	end

	local function renderGive()
		giveButton.Text = if receiver
			then `Give to {receiver.DisplayName}`
			else "No one near to give to"
		giveButton.BackgroundColor3 = if receiver then Panel.AccentColor else Panel.OffColor
		giveButton.TextSize = if receiver then 17 else 14
	end

	local function getAmount(): number
		return if isAll and selectedId then getShownItems()[selectedId] or 1 else 1
	end

	function render()
		if not panel:IsOpen() then
			return
		end
		if selectedId and not getShownItems()[selectedId] then
			selectedId = nil
		end
		selectedId = selectedId or next(getShownItems()) :: string?
		local inventory = InventoryClientService:GetInventory()
		local limits = {
			Items = ItemCatalog.Items :: any,
			BagSlots = ItemCatalog.BagSlots,
			StorageSlots = ItemCatalog.StorageSlots,
		}
		local bagCount = InventoryRules.countSlots(inventory.Items, limits)
		local storageCount = InventoryRules.countSlots(inventory.Storage, limits)
		bagTab.Text = `Bag {bagCount}/{InventoryRules.getBagSlots(inventory, limits)}`
		bagTab.BackgroundColor3 = if isShowingStorage then Panel.TileColor else Panel.AccentColor
		storageTab.Text = `Storage {storageCount}/{ItemCatalog.StorageSlots}`
		storageTab.BackgroundColor3 = if isShowingStorage
			then Panel.AccentColor
			else Panel.TileColor
		storageTab.Visible = isAtStorage
		renderTiles()

		local item = selectedId and ItemCatalog.Items[selectedId]
		details.Visible = item ~= nil
		emptyLabel.Visible = item == nil
		if not item then
			return
		end
		local slot = item.EquipSlot
		nameLabel.Text = item.Name
		descriptionLabel.Text = item.Description
		amountButton.Text = `Amount: {if isAll then `all ({getAmount()})` else "1"}`
		amountButton.Visible = (getShownItems()[selectedId :: string] or 0) > 1
		moveButton.Text = if isShowingStorage then "Take" else "Store"
		moveButton.Visible = isAtStorage
		equipButton.Text = if slot and inventory.Equipped[slot] == selectedId
			then "Take off"
			else "Equip"
		equipButton.Visible = slot ~= nil and not isShowingStorage
		giveButton.Visible = not isShowingStorage
		dropButton.Visible = not isShowingStorage
		renderGive()
	end

	local function open(near: { Position: Vector3, Distance: number }?)
		isAtStorage = near ~= nil
		isShowingStorage = false
		isAll = false
		receiver = findReceiver()
		panel:Open(bagTab, near)
		render()
	end
	local function toggle()
		if panel:IsOpen() then
			panel:Close()
		else
			open()
		end
	end

	local function onPressed(button: TextButton, press: (id: string) -> ())
		button.Activated:Connect(function()
			if selectedId then
				press(selectedId)
			end
		end)
	end
	onPressed(amountButton, function()
		isAll = not isAll
		render()
	end)
	onPressed(moveButton, function(id)
		InventoryClientService:Request(
			if isShowingStorage then "Take" else "Store",
			id,
			getAmount()
		)
	end)
	onPressed(equipButton, function(id)
		InventoryClientService:Request(
			if equipButton.Text == "Equip" then "Equip" else "Unequip",
			id,
			1
		)
	end)
	onPressed(giveButton, function(id)
		if receiver then
			InventoryClientService:Request("Give", id, getAmount(), receiver)
		end
	end)
	onPressed(dropButton, function(id)
		InventoryClientService:Request("Drop", id, getAmount())
	end)
	local function showTab(isStorage: boolean)
		isShowingStorage = isStorage
		selectedId = nil
		isAll = false
		render()
	end
	bagTab.Activated:Connect(function()
		showTab(false)
	end)
	storageTab.Activated:Connect(function()
		showTab(true)
	end)
	bagButton.Activated:Connect(toggle)
	ContextActionService:BindAction("ToggleInventory", function(_, state, input)
		-- While the bag is open, the D-pad moves between its buttons.
		if panel:IsOpen() and input.KeyCode == Enum.KeyCode.DPadUp then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			toggle()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.B, Enum.KeyCode.DPadUp)

	local function showKeyHint()
		local isKeyboard = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		bagButton.Text = if isKeyboard then "Bag\n[B]" else "Bag"
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(showKeyHint)
	showKeyHint()

	InventoryClientService:ObserveChanged(render)
	InventoryClientService:ObserveStorageOpened(function(position, distance)
		open({ Position = position, Distance = distance })
	end)
	while true do
		task.wait(WATCH_SECONDS)
		if panel:IsOpen() then
			receiver = findReceiver()
			renderGive()
		end
	end
end

function Module:Init()
	-- Roblox's own tool bar would let players put away items behind the inventory's back.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	task.spawn(buildAsync)
end

return Module

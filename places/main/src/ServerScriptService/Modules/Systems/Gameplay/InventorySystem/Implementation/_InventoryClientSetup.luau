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

const PANEL_SIZE = Vector2.new(620, 364)
const PANEL_COLOR = Color3.fromRGB(20, 24, 32)
const TILE_COLOR = Color3.fromRGB(42, 49, 64)
const ACCENT_COLOR = Color3.fromRGB(38, 110, 190)
const OFF_COLOR = Color3.fromRGB(34, 38, 48)
const WHITE = Color3.new(1, 1, 1)
-- Keep below the server's GIVE_DISTANCE, so a name that is offered can be given to.
const GIVE_DISTANCE = 10
const WATCH_SECONDS = 0.3

local Module = {}

local isOpen = false
local isShowingStorage = false
local storage = nil :: { Position: Vector3, Distance: number }?
local selectedId = nil :: string?
local isAll = false
local receiver = nil :: Player?

local function create(className: string, properties: { [string]: any }, parent: Instance?): any
	local instance = Instance.new(className) :: any
	for name, value in properties do
		instance[name] = value
	end
	instance.Parent = parent
	return instance
end

local function createButton(text: string, size: UDim2, parent: Instance): TextButton
	local button = create("TextButton", {
		Text = text,
		Size = size,
		BackgroundColor3 = ACCENT_COLOR,
		TextColor3 = WHITE,
		TextSize = 17,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Enum.Font.GothamMedium,
	}, parent)
	create("UICorner", {}, button)
	return button
end

local function createLabel(properties: { [string]: any }, parent: Instance): TextLabel
	local label = create("TextLabel", {
		BackgroundTransparency = 1,
		TextColor3 = WHITE,
		TextSize = 15,
		TextWrapped = true,
		Font = Enum.Font.GothamMedium,
	}, parent)
	for name, value in properties do
		label[name] = value
	end
	return label
end

local function showItem(id: string, parent: Instance)
	local view = create("ViewportFrame", {
		Size = UDim2.new(1, 0, 1, -18),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(190, 190, 190),
	}, parent)
	local part = ItemModels.create(id)
	part.Parent = view
	local camera = create("Camera", { FieldOfView = 30 }, view)
	local distance = part.Size.Magnitude * 1.9
	camera.CFrame = CFrame.lookAt(Vector3.new(0.8, 0.45, 0.6).Unit * distance, Vector3.zero)
	view.CurrentCamera = camera
end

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
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = create("ScreenGui", {
		Name = "Inventory",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 5,
	})
	-- shortcut: a plain button, until the HUD in Build 22 places it with the others.
	local bagButton = createButton("Bag", UDim2.fromOffset(60, 52), gui)
	bagButton.AnchorPoint = Vector2.new(1, 0.5)
	bagButton.Position = UDim2.new(1, -10, 0.5, 0)
	bagButton.BackgroundColor3 = PANEL_COLOR
	bagButton.BackgroundTransparency = 0.2

	-- A modal button also frees the mouse in first person and stops clicks reaching the world.
	local panel = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Modal = true,
		Selectable = false,
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(PANEL_SIZE.X, PANEL_SIZE.Y),
		BackgroundColor3 = PANEL_COLOR,
		BackgroundTransparency = 0.08,
	}, gui)
	create("UICorner", {}, panel)
	local scale = create("UIScale", {}, panel)
	local function fitScreen()
		local room = gui.AbsoluteSize - Vector2.new(24, 16)
		scale.Scale = math.clamp(math.min(room.X / PANEL_SIZE.X, room.Y / PANEL_SIZE.Y), 0.5, 1.5)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)

	local bagTab = createButton("", UDim2.fromOffset(150, 44), panel)
	bagTab.Position = UDim2.fromOffset(12, 8)
	local storageTab = createButton("", UDim2.fromOffset(170, 44), panel)
	storageTab.Position = UDim2.fromOffset(170, 8)
	local closeButton = createButton("X", UDim2.fromOffset(44, 44), panel)
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.new(1, -12, 0, 8)
	closeButton.BackgroundColor3 = TILE_COLOR

	local grid = create("ScrollingFrame", {
		Position = UDim2.fromOffset(12, 62),
		Size = UDim2.fromOffset(388, PANEL_SIZE.Y - 74),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Selectable = false,
	}, panel)
	create("UIGridLayout", {
		CellSize = UDim2.fromOffset(88, 88),
		CellPadding = UDim2.fromOffset(7, 7),
		SortOrder = Enum.SortOrder.Name,
	}, grid)
	create("UIPadding", {
		PaddingTop = UDim.new(0, 3),
		PaddingLeft = UDim.new(0, 3),
	}, grid)
	local emptyLabel = createLabel({
		Text = "Nothing here yet.",
		Position = UDim2.fromOffset(12, 62),
		Size = UDim2.fromOffset(388, 120),
	}, panel)

	local details = create("Frame", {
		Position = UDim2.fromOffset(410, 62),
		Size = UDim2.fromOffset(198, PANEL_SIZE.Y - 74),
		BackgroundTransparency = 1,
	}, panel)
	create("UIListLayout", {
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, details)
	local nameLabel = createLabel({
		Size = UDim2.new(1, 0, 0, 22),
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, details)
	local descriptionLabel = createLabel({
		Size = UDim2.new(1, 0, 0, 36),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, details)
	local rowSize = UDim2.new(1, 0, 0, 40)
	local amountButton = createButton("", rowSize, details)
	amountButton.BackgroundColor3 = TILE_COLOR
	local moveButton = createButton("", rowSize, details)
	local equipButton = createButton("", rowSize, details)
	local giveButton = createButton("", rowSize, details)
	local dropButton = createButton("Drop", rowSize, details)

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
			local tile = createButton("", UDim2.new(), grid)
			tile.Name = item.Name
			tile.BackgroundColor3 = TILE_COLOR
			if isSelected then
				create("UIStroke", {
					Color = WHITE,
					Thickness = 2,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}, tile)
			end
			showItem(id, tile)
			createLabel({
				Text = item.Name,
				Size = UDim2.new(1, -4, 0, 18),
				Position = UDim2.new(0, 2, 1, -20),
				TextSize = 13,
				TextWrapped = false,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}, tile)
			createLabel({
				Text = `x{amount}`,
				Size = UDim2.fromOffset(44, 18),
				Position = UDim2.new(1, -48, 0, 3),
				TextXAlignment = Enum.TextXAlignment.Right,
				TextStrokeTransparency = 0.4,
			}, tile)
			if not isShowingStorage and item.EquipSlot and equipped[item.EquipSlot] == id then
				createLabel({
					Text = "On",
					Size = UDim2.fromOffset(28, 18),
					Position = UDim2.fromOffset(4, 3),
					BackgroundTransparency = 0,
					BackgroundColor3 = ACCENT_COLOR,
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
		giveButton.BackgroundColor3 = if receiver then ACCENT_COLOR else OFF_COLOR
		giveButton.TextSize = if receiver then 17 else 14
	end

	local function getAmount(): number
		return if isAll and selectedId then getShownItems()[selectedId] or 1 else 1
	end

	function render()
		if not isOpen then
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
		bagTab.BackgroundColor3 = if isShowingStorage then TILE_COLOR else ACCENT_COLOR
		storageTab.Text = `Storage {storageCount}/{ItemCatalog.StorageSlots}`
		storageTab.BackgroundColor3 = if isShowingStorage then ACCENT_COLOR else TILE_COLOR
		storageTab.Visible = storage ~= nil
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
		moveButton.Visible = storage ~= nil
		equipButton.Text = if slot and inventory.Equipped[slot] == selectedId
			then "Take off"
			else "Equip"
		equipButton.Visible = slot ~= nil and not isShowingStorage
		giveButton.Visible = not isShowingStorage
		dropButton.Visible = not isShowingStorage
		renderGive()
	end

	local function setOpen(newIsOpen: boolean)
		isOpen = newIsOpen
		panel.Visible = isOpen
		if not isOpen then
			storage = nil
			isShowingStorage = false
			ContextActionService:UnbindAction("CloseInventory")
			if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
				GuiService.SelectedObject = nil
			end
			return
		end
		isAll = false
		receiver = findReceiver()
		fitScreen()
		render()
		-- Above crouching, which also uses this button.
		ContextActionService:BindActionAtPriority("CloseInventory", function(_, state)
			if state == Enum.UserInputState.Begin then
				setOpen(false)
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = grid:FindFirstChildWhichIsA("TextButton") or closeButton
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
	closeButton.Activated:Connect(function()
		setOpen(false)
	end)
	bagButton.Activated:Connect(function()
		setOpen(not isOpen)
	end)
	ContextActionService:BindAction("ToggleInventory", function(_, state, input)
		-- While the bag is open, the D-pad moves between its buttons.
		if isOpen and input.KeyCode == Enum.KeyCode.DPadUp then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			setOpen(not isOpen)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.B, Enum.KeyCode.DPadUp)

	local function showKeyHint()
		local isKeyboard = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		bagButton.Text = if isKeyboard then "Bag\n[B]" else "Bag"
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(showKeyHint)
	showKeyHint()
	gui.Parent = playerGui

	InventoryClientService:ObserveChanged(render)
	InventoryClientService:ObserveStorageOpened(function(position, distance)
		storage = { Position = position, Distance = distance }
		setOpen(true)
	end)
	while true do
		task.wait(WATCH_SECONDS)
		if not isOpen then
			continue
		end
		receiver = findReceiver()
		renderGive()
		local character = Players.LocalPlayer.Character
		if storage and character then
			local offset = character:GetPivot().Position - storage.Position
			if offset.Magnitude > storage.Distance then
				setOpen(false)
			end
		end
	end
end

function Module:Init()
	-- Roblox's own tool bar would let players put away items behind the inventory's back.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	task.spawn(buildAsync)
end

return Module

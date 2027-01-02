--!strict

-- The screen for choosing furniture, colors, and upgrades for a home. Client only.

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const CurrencyClientService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyClientService"
)
const DecorCatalog = require("./DecorCatalog")
const DecorClientService = require("../SystemPackage/DecorClientService")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

type Tab = "Furniture" | "Colors" | "Upgrades"

const PANEL_SIZE = Vector2.new(700, 364)
const TABS = { "Furniture", "Colors", "Upgrades" } :: { Tab }
const TAB_ICONS = { Furniture = "🛋", Colors = "🎨", Upgrades = "⬆" } :: { [Tab]: string }
const TOP = 64
const FIELD_OF_VIEW = 30
const SURFACES = {
	{ Id = "Walls", Title = "Walls" },
	{ Id = "Floors", Title = "Floor of the room you're in" },
	{ Id = "Lights", Title = "Lights" },
}

local Module = {}

local function addPicture(kind: string, parent: Instance)
	local folder = ReplicatedStorage:FindFirstChild("Furniture")
	local source = folder and folder:FindFirstChild(kind) :: Model?
	if not source then
		return
	end
	local view = Panel.create("ViewportFrame", {
		Position = UDim2.fromOffset(6, 4),
		Size = UDim2.new(1, -12, 0, 72),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 170, 176),
		LightColor = Color3.fromRGB(255, 240, 220),
		LightDirection = Vector3.new(0.6, -1, 0.8),
	}, parent)
	local model = source:Clone()
	model.Parent = view
	local box, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	-- From in front, off to one side and above.
	local direction = Vector3.new(0.5, 0.45, -1).Unit
	local distance = size.Magnitude / 2 / math.tan(math.rad(FIELD_OF_VIEW / 2))
	camera.CFrame = CFrame.lookAt(box.Position + direction * distance, box.Position)
	camera.Parent = view
	view.CurrentCamera = camera
end

local function addGrid(
	parent: Instance,
	cell: Vector2,
	order: number?,
	isList: boolean?,
	top: number?
): GuiObject
	local grid: any
	if isList then
		grid = Panel.createList(
			UDim2.fromOffset(12, top or TOP),
			UDim2.fromOffset(PANEL_SIZE.X - 24, PANEL_SIZE.Y - 12 - (top or TOP)),
			parent
		)
	else
		grid = Panel.create("Frame", {
			Size = UDim2.new(1, -10, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = order or 0,
		}, parent)
	end
	Panel.create("UIGridLayout", {
		CellSize = UDim2.fromOffset(cell.X, cell.Y),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	return grid
end

local function sortByPrice(map: { [string]: any }): { string }
	local ids = {}
	for id in map do
		table.insert(ids, id)
	end
	table.sort(ids, function(first, second)
		local a, b = map[first], map[second]
		return if a.Price == b.Price then a.Name < b.Name else a.Price < b.Price
	end)
	return ids
end

local function addStyle(
	grid: Instance,
	order: number,
	style: DecorCatalog.Style,
	isChosen: boolean,
	onPressed: () -> ()
)
	local tile = Panel.createButton("", UDim2.new(), grid)
	tile.Name = style.Name
	tile.LayoutOrder = order
	tile.BackgroundColor3 = if isChosen then Panel.SelectedColor else Panel.TileColor
	local swatch = Panel.create("Frame", {
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(1, -16, 0, 26),
		BackgroundColor3 = style.Color,
	}, tile)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 4) }, swatch)
	Panel.createLabel({
		Text = string.gsub(string.gsub(style.Name, " %l+s$", ""), " floor$", ""),
		Position = UDim2.fromOffset(4, 36),
		Size = UDim2.new(1, -8, 0, 20),
		TextSize = 13,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, tile)
	tile.Activated:Connect(onPressed)
end

export type DecorPanel = { Open: (tab: Tab?) -> (), Close: () -> () }

-- onChosen runs with an item the player wants to put in the home.
function Module.newAsync(onChosen: (kind: string) -> ()): DecorPanel
	local panel = Panel.newAsync("Decor", PANEL_SIZE)
	local root = panel.Root
	local balanceLabel = Panel.createLabel({
		RichText = true,
		Position = UDim2.fromOffset(430, 8),
		Size = UDim2.fromOffset(200, 44),
		TextXAlignment = Enum.TextXAlignment.Right,
	}, root)
	local page = Panel.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, root)
	local tabs = {} :: { [Tab]: TextButton }
	local shownTab: Tab = "Furniture"
	local shownGroup: DecorCatalog.Group = "Seats"
	local render: () -> ()

	local function renderFurniture(state: DecorClientService.State)
		for index, group in DecorCatalog.Groups do
			local chip = Panel.createButton(group, UDim2.fromOffset(88, 40), page)
			chip.Name = group
			chip.Position = UDim2.fromOffset(12 + (index - 1) * 94, TOP)
			chip.TextSize = 16
			chip.BackgroundColor3 = if group == shownGroup
				then Panel.SelectedColor
				else Panel.TileColor
			chip.Activated:Connect(function()
				shownGroup = group :: DecorCatalog.Group
				render()
			end)
		end
		Panel.createLabel({
			Text = `{state.Count} of {state.Limit}`,
			Position = UDim2.fromOffset(578, TOP),
			Size = UDim2.fromOffset(106, 40),
			TextColor3 = if state.Count >= state.Limit then Panel.DangerColor else Panel.MutedColor,
			TextXAlignment = Enum.TextXAlignment.Right,
		}, page)
		local grid = addGrid(page, Vector2.new(127, 118), nil, true, TOP + 48)
		for order, kind in sortByPrice(DecorCatalog.Items) do
			local item = DecorCatalog.Items[kind] :: DecorCatalog.Item
			if item.Group ~= shownGroup then
				continue
			end
			local stored = state.Stock[kind]
			local tile = Panel.createButton("", UDim2.new(), grid)
			tile.Name = kind
			tile.LayoutOrder = order
			tile.BackgroundColor3 = Panel.TileColor
			addPicture(kind, tile)
			for index, text in
				{ item.Name, if stored then `You have {stored}` else formatMoney(item.Price) }
			do
				Panel.createLabel({
					Text = text,
					Position = UDim2.fromOffset(4, 58 + index * 19),
					Size = UDim2.new(1, -8, 0, 18),
					TextSize = 14,
					Font = if index == 1 then Panel.BoldFont else Panel.Font,
					TextColor3 = if index == 1
						then Panel.TextColor
						elseif stored then Panel.AccentColor
						else Panel.MoneyColor,
					TextWrapped = false,
					TextTruncate = Enum.TextTruncate.AtEnd,
				}, tile)
			end
			tile.Activated:Connect(function()
				panel:Close()
				onChosen(kind)
			end)
		end
	end

	local function createColumn(): ScrollingFrame
		local column = Panel.createList(
			UDim2.fromOffset(12, TOP),
			UDim2.fromOffset(PANEL_SIZE.X - 24, PANEL_SIZE.Y - 12 - TOP),
			page
		)
		Panel.create("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, column)
		return column
	end

	local function renderColors(state: DecorClientService.State)
		local column = createColumn()
		for index, surface in SURFACES do
			local styles = DecorCatalog.Styles[surface.Id]
			local ids = sortByPrice(styles)
			local first = styles[ids[1]] :: DecorCatalog.Style
			local needed = first.Upgrade
			local isLocked = needed ~= nil and not state.Upgrades[needed]
			local price = if isLocked
				then `🔒 Needs {(DecorCatalog.Upgrades[needed :: string] :: any).Name}`
				elseif first.Price == 0 then "Free"
				else formatMoney(first.Price)
			Panel.createLabel({
				RichText = true,
				Text = `{surface.Title}   {Panel.tint(price, Panel.MoneyColor)}`,
				Size = UDim2.new(1, -10, 0, 24),
				LayoutOrder = index * 2,
				Font = Panel.BoldFont,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, column)
			local grid = addGrid(column, Vector2.new(89, 60), index * 2 + 1)
			for order, id in ids do
				addStyle(
					grid,
					order,
					styles[id] :: DecorCatalog.Style,
					state.Styles[surface.Id] == id,
					function()
						DecorClientService:SetStyle(surface.Id, id)
					end
				)
			end
		end
	end

	local function renderUpgrades(state: DecorClientService.State)
		local column = createColumn()
		for order, id in { "Storage", "Lights", "Alarm" } do
			local upgrade = DecorCatalog.Upgrades[id] :: DecorCatalog.Upgrade
			local level = state.Upgrades[id] or 0
			local price = upgrade.Prices[level + 1]
			local detail = if #upgrade.Prices > 1
				then `{upgrade.Text}  ({level} of {#upgrade.Prices})`
				else upgrade.Text
			local options = {} :: { Panel.Option }
			if price then
				table.insert(options, {
					Text = formatMoney(price),
					OnPressed = function()
						DecorClientService:BuyUpgrade(id)
					end,
				})
			end
			Panel.createRow(
				column,
				order,
				if price then `{upgrade.Icon}  {upgrade.Name}` else `✔  {upgrade.Name}`,
				detail,
				options
			)
		end
	end

	render = function()
		local state = DecorClientService:GetState()
		if not state then
			panel:Close()
			return
		end
		local old = page:FindFirstChildWhichIsA("ScrollingFrame")
		local scroll = if old then old.CanvasPosition else Vector2.zero
		page:ClearAllChildren()
		for name, button in tabs :: { [Tab]: TextButton } do
			button.BackgroundColor3 = if name == shownTab
				then Panel.SelectedColor
				else Panel.TileColor
		end
		if shownTab == "Furniture" then
			renderFurniture(state)
		elseif shownTab == "Colors" then
			renderColors(state)
			-- So that trying colors doesn't jump back to the top.
			local list = page:FindFirstChildWhichIsA("ScrollingFrame") :: ScrollingFrame
			task.defer(function()
				list.CanvasPosition = scroll
			end)
		else
			renderUpgrades(state)
		end
	end

	for index, tab in TABS do
		local button =
			Panel.createButton(`{TAB_ICONS[tab :: Tab]} {tab}`, UDim2.fromOffset(132, 42), root)
		button.Name = tab
		button.Position = UDim2.fromOffset(12 + (index - 1) * 138, 7)
		button.Activated:Connect(function()
			shownTab = tab :: Tab
			render()
		end)
		tabs[tab :: Tab] = button
	end
	panel.OnClosed = function()
		page:ClearAllChildren()
	end
	CurrencyClientService:ObserveChanged(function()
		local account = CurrencyClientService:GetAccount()
		balanceLabel.Text =
			`{Panel.tint(formatMoney(account.Cash), Panel.MoneyColor)}   Bank {formatMoney(
				account.Bank
			)}`
	end)
	DecorClientService:ObserveChanged(function()
		if panel:IsOpen() then
			render()
		end
	end)
	return {
		Open = function(tab: Tab?)
			shownTab = tab or shownTab
			render()
			panel:Open(tabs[shownTab])
		end,
		Close = function()
			panel:Close()
		end,
	}
end

return Module

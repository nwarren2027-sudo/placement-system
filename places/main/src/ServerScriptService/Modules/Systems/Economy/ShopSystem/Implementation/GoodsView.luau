--!strict

--[[
	The part that shop screens share: tabs, a list of items, and a card that shows the
	chosen one with how many and the total.
]]

const GuiService = game:GetService("GuiService")

const ItemCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemCatalog"
)
const ItemModels = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemModels"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

-- Most is how many can be chosen. At none, OffText says why.
export type Row = { Id: string, Price: number, Most: number, Note: string?, OffText: string? }
export type Page = { Tabs: { string }, Tab: string, Action: string, Empty: string?, Rows: { Row } }
export type Config = {
	OnTab: (name: string) -> (),
	OnPressed: (itemId: string, amount: number, price: number) -> (),
}
export type View = {
	Show: (page: Page) -> (),
	-- Clears the choice, so that the next page starts on its first item.
	Reset: () -> (),
	-- Hides the list and card but not the tabs, for a tab with something else on it.
	SetListVisible: (isVisible: boolean) -> (),
	Button: TextButton,
}

const MARGIN, GAP, TOP = 12, 8, 66
const LIST_WIDTH = 398
const CARD_LEFT = MARGIN + LIST_WIDTH + GAP
const TAB_HEIGHT, ROW_HEIGHT = 44, 52
const MIN_TABS = 3

local Module = {}

Module.PanelSize = Vector2.new(660, 372)
Module.ListTop = TOP + TAB_HEIGHT + GAP

const CARD_WIDTH = Module.PanelSize.X - CARD_LEFT - MARGIN

function Module.create(root: GuiObject, config: Config): View
	local left = Enum.TextXAlignment.Left
	local tabs = Panel.create("Frame", {
		Position = UDim2.fromOffset(MARGIN, TOP),
		Size = UDim2.fromOffset(LIST_WIDTH, TAB_HEIGHT),
		BackgroundTransparency = 1,
	}, root) :: Frame
	local list = Panel.createList(
		UDim2.fromOffset(MARGIN, Module.ListTop),
		UDim2.fromOffset(LIST_WIDTH, Module.PanelSize.Y - Module.ListTop - MARGIN),
		root
	)
	Panel.create("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, list)

	local card = Panel.createCard({
		Position = UDim2.fromOffset(CARD_LEFT, TOP),
		Size = UDim2.fromOffset(CARD_WIDTH, Module.PanelSize.Y - TOP - MARGIN),
	}, root)
	local picture = Panel.create("Frame", {
		Position = UDim2.fromOffset((CARD_WIDTH - 104) / 2, 2),
		Size = UDim2.fromOffset(104, 92),
		BackgroundTransparency = 1,
	}, card) :: Frame
	local function addText(y: number, height: number, properties: { [string]: any }): TextLabel
		local label = Panel.createLabel(properties, card)
		label.Position = UDim2.fromOffset(12, y)
		label.Size = UDim2.new(1, -24, 0, height)
		return label
	end
	local nameLabel = addText(92, 22, { TextSize = 19, Font = Panel.BoldFont })
	local detailLabel = addText(114, 34, { TextSize = 14, TextColor3 = Panel.MutedColor })
	local function addStep(text: string, x: number): TextButton
		local button = Panel.createButton(text, UDim2.fromOffset(52, 44), card)
		button.Name = if x < 50 then "Fewer" else "More"
		button.Position = UDim2.fromOffset(x, 152)
		button.TextSize = 26
		button.BackgroundColor3 = Panel.TileColor
		return button
	end
	local fewer, more = addStep("−", 12), addStep("+", CARD_WIDTH - 64)
	local amountLabel = addText(152, 44, { TextSize = 22, Font = Panel.BoldFont })
	addText(200, 24, { Text = "Total", TextXAlignment = left, TextColor3 = Panel.MutedColor })
	local totalLabel = addText(200, 24, {
		TextSize = 20,
		TextColor3 = Panel.MoneyColor,
		Font = Panel.BoldFont,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local button = Panel.createButton("", UDim2.fromOffset(CARD_WIDTH - 24, 54), card)
	button.Name = "Act"
	button.Position = UDim2.fromOffset(12, 230)
	button.TextSize = 20

	local page = nil :: Page?
	local chosen = nil :: Row?
	local shownId = nil :: string?
	local amount = 1
	local isListVisible = true

	local function renderCard()
		local row = chosen
		local item = row and ItemCatalog.Items[row.Id]
		card.Visible = isListVisible and item ~= nil
		if not page or not row or not item then
			return
		end
		amount = math.clamp(amount, 1, math.max(1, row.Most))
		if shownId ~= row.Id then
			shownId = row.Id
			picture:ClearAllChildren()
			ItemModels.createView(row.Id, UDim2.fromScale(1, 1), picture)
		end
		nameLabel.Text = item.Name
		detailLabel.Text = item.Description
		amountLabel.Text = tostring(amount)
		totalLabel.Text = formatMoney(row.Price * amount)
		fewer.BackgroundColor3 = if amount > 1 then Panel.TileColor else Panel.OffColor
		more.BackgroundColor3 = if amount < row.Most then Panel.TileColor else Panel.OffColor
		button.Text = if row.Most > 0 then page.Action else row.OffText or "Sold out"
		button.BackgroundColor3 = if row.Most > 0 then Panel.AccentColor else Panel.OffColor
	end

	local render: () -> ()

	local function addRow(order: number, row: Row, item: ItemCatalog.Item)
		local isChosen = chosen ~= nil and chosen.Id == row.Id
		local tile = Panel.createButton("", UDim2.new(1, -10, 0, ROW_HEIGHT), list)
		tile.Name = row.Id
		tile.LayoutOrder = order
		tile.BackgroundColor3 = if isChosen then Panel.SelectedColor else Panel.TileColor
		ItemModels.createView(row.Id, UDim2.fromOffset(ROW_HEIGHT, ROW_HEIGHT), tile)
		Panel.createLabel({
			Text = item.Name,
			Position = UDim2.fromOffset(64, 0),
			Size = UDim2.new(1, -240, 1, 0),
			TextSize = 18,
			TextXAlignment = left,
		}, tile)
		Panel.createLabel({
			Text = if row.Most > 0 then row.Note or "" else row.OffText or "Sold out",
			Position = UDim2.new(1, -176, 0, 0),
			Size = UDim2.new(0, 86, 1, 0),
			TextSize = 14,
			TextColor3 = if row.Most > 0 then Panel.MutedColor else Panel.DangerColor,
			TextXAlignment = Enum.TextXAlignment.Right,
		}, tile)
		Panel.createLabel({
			Text = formatMoney(row.Price),
			Position = UDim2.new(1, -84, 0, 0),
			Size = UDim2.new(0, 72, 1, 0),
			TextSize = 18,
			TextColor3 = Panel.MoneyColor,
			Font = Panel.BoldFont,
			TextXAlignment = Enum.TextXAlignment.Right,
		}, tile)
		tile.Activated:Connect(function()
			if not isChosen then
				chosen, amount = row, 1
				render()
			end
		end)
	end

	render = function()
		if not page then
			return
		end
		local selected = GuiService.SelectedObject
		local selectedName = selected and selected:IsDescendantOf(root) and selected.Name
		tabs:ClearAllChildren()
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local count = math.max(MIN_TABS, #page.Tabs)
		local width = (LIST_WIDTH - GAP * (count - 1)) / count
		for index, name in page.Tabs do
			local tab = Panel.createButton(name, UDim2.fromOffset(width, TAB_HEIGHT), tabs)
			tab.Name = `Tab{name}`
			tab.Position = UDim2.fromOffset((index - 1) * (width + GAP), 0)
			tab.BackgroundColor3 = if name == page.Tab then Panel.SelectedColor else Panel.TileColor
			tab.Activated:Connect(function()
				config.OnTab(name)
			end)
		end
		-- The chosen item again with its new price, or the first when it is gone.
		local newChoice = nil :: Row?
		for _, row in page.Rows do
			if chosen and row.Id == chosen.Id then
				newChoice = row
			end
		end
		chosen = newChoice or page.Rows[1]
		for index, row in page.Rows do
			local item = ItemCatalog.Items[row.Id]
			if item then
				addRow(index, row, item)
			end
		end
		if #page.Rows == 0 and page.Empty then
			Panel.createLabel({
				Text = page.Empty,
				Size = UDim2.new(1, -10, 0, 60),
				TextColor3 = Panel.MutedColor,
			}, list)
		end
		renderCard()
		if selectedName then
			GuiService.SelectedObject = root:FindFirstChild(selectedName, true) :: GuiObject?
				or tabs:FindFirstChildWhichIsA("TextButton")
		end
	end

	local function step(change: number)
		amount += change
		renderCard()
	end
	fewer.Activated:Connect(function()
		step(-1)
	end)
	more.Activated:Connect(function()
		step(1)
	end)
	button.Activated:Connect(function()
		if chosen and chosen.Most > 0 then
			config.OnPressed(chosen.Id, amount, chosen.Price)
		end
	end)
	return {
		Show = function(newPage)
			page = newPage
			render()
		end,
		Reset = function()
			chosen, amount = nil, 1
			list.CanvasPosition = Vector2.zero
		end,
		SetListVisible = function(isVisible)
			isListVisible = isVisible
			list.Visible = isVisible
			renderCard()
		end,
		Button = button,
	}
end

return Module

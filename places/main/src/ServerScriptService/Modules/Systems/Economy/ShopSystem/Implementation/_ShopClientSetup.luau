--!strict

const GuiService = game:GetService("GuiService")

const CurrencyClientService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyClientService"
)
const ItemCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemCatalog"
)
const ItemModels = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemModels"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const ShopClientService = require("../SystemPackage/ShopClientService")
const ShopTypes = require("../SystemPackage/ShopTypes")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const PANEL_SIZE = Vector2.new(660, 372)
const MARGIN, GAP = 12, 8
const LIST_WIDTH = 398
const CARD_LEFT = MARGIN + LIST_WIDTH + GAP
const CARD_WIDTH = PANEL_SIZE.X - CARD_LEFT - MARGIN
const TOP = 66
const TAB_HEIGHT, ROW_HEIGHT = 44, 52
const CATEGORIES = { "Food", "Drinks", "Supplies" }

local Module = {}

local function buildAsync()
	local panel = Panel.newAsync("Shop", PANEL_SIZE)
	local root = panel.Root
	local left = Enum.TextXAlignment.Left
	local title = Panel.createLabel({
		Position = UDim2.fromOffset(16, 6),
		Size = UDim2.fromOffset(360, 26),
		TextSize = 20,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Panel.BoldFont,
		TextXAlignment = left,
	}, root)
	local sellerLabel = Panel.createLabel({
		Position = UDim2.fromOffset(16, 31),
		Size = UDim2.fromOffset(360, 20),
		TextSize = 15,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Panel.MutedColor,
		TextXAlignment = left,
	}, root)
	local balanceLabel = Panel.createLabel({
		RichText = true,
		Position = UDim2.fromOffset(376, 6),
		Size = UDim2.fromOffset(216, 46),
		TextXAlignment = Enum.TextXAlignment.Right,
	}, root)
	local tabs = Panel.create("Frame", {
		Position = UDim2.fromOffset(MARGIN, TOP),
		Size = UDim2.fromOffset(LIST_WIDTH, TAB_HEIGHT),
		BackgroundTransparency = 1,
	}, root) :: Frame
	local listTop = TOP + TAB_HEIGHT + GAP
	local list = Panel.createList(
		UDim2.fromOffset(MARGIN, listTop),
		UDim2.fromOffset(LIST_WIDTH, PANEL_SIZE.Y - listTop - MARGIN),
		root
	)
	Panel.create("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, list)

	local card = Panel.createCard({
		Position = UDim2.fromOffset(CARD_LEFT, TOP),
		Size = UDim2.fromOffset(CARD_WIDTH, PANEL_SIZE.Y - TOP - MARGIN),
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
	local totalText = addText(200, 24, { Text = "Total", TextXAlignment = left })
	totalText.TextColor3 = Panel.MutedColor
	local totalLabel = addText(200, 24, {
		TextSize = 20,
		TextColor3 = Panel.MoneyColor,
		Font = Panel.BoldFont,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local buyButton = Panel.createButton("Buy", UDim2.fromOffset(CARD_WIDTH - 24, 54), card)
	buyButton.Name = "Buy"
	buyButton.Position = UDim2.fromOffset(12, 230)
	buyButton.TextSize = 20

	local offer = nil :: ShopTypes.Offer?
	local category = "Food"
	local selectedId = ""
	local shownId = nil :: string?
	local amount = 1

	local function getGoods(): ShopTypes.Goods?
		return offer and offer.Goods[selectedId]
	end

	local function getMost(goods: ShopTypes.Goods): number
		return math.min(ShopTypes.MaxAmount, goods.Left or ShopTypes.MaxAmount)
	end

	local function renderCard()
		local item, goods = ItemCatalog.Items[selectedId], getGoods()
		card.Visible = item ~= nil and goods ~= nil
		if not item or not goods then
			return
		end
		amount = math.clamp(amount, 1, math.max(1, getMost(goods)))
		if shownId ~= selectedId then
			shownId = selectedId
			picture:ClearAllChildren()
			ItemModels.createView(selectedId, UDim2.fromScale(1, 1), picture)
		end
		local isSoldOut = goods.Left ~= nil and goods.Left < 1
		nameLabel.Text = item.Name
		detailLabel.Text = item.Description
		amountLabel.Text = tostring(amount)
		totalLabel.Text = formatMoney(goods.Price * amount)
		fewer.BackgroundColor3 = if amount > 1 then Panel.TileColor else Panel.OffColor
		more.BackgroundColor3 = if amount < getMost(goods) then Panel.TileColor else Panel.OffColor
		buyButton.Text = if isSoldOut then "Sold out" else "🛒  Buy"
		buyButton.BackgroundColor3 = if isSoldOut then Panel.OffColor else Panel.AccentColor
	end

	local render: () -> ()

	local function addRow(id: string, item: ItemCatalog.Item, goods: ShopTypes.Goods)
		local isSoldOut = goods.Left ~= nil and goods.Left < 1
		local row = Panel.createButton("", UDim2.new(1, -10, 0, ROW_HEIGHT), list)
		row.Name = id
		-- Cheapest first.
		row.LayoutOrder = goods.Price
		row.BackgroundColor3 = if id == selectedId then Panel.SelectedColor else Panel.TileColor
		ItemModels.createView(id, UDim2.fromOffset(ROW_HEIGHT, ROW_HEIGHT), row)
		Panel.createLabel({
			Text = item.Name,
			Position = UDim2.fromOffset(64, 0),
			Size = UDim2.new(1, -230, 1, 0),
			TextSize = 18,
			TextXAlignment = left,
		}, row)
		Panel.createLabel({
			Text = if isSoldOut
				then "Sold out"
				elseif goods.Left and goods.Left <= ShopTypes.MaxAmount then `{goods.Left} left`
				else "",
			Position = UDim2.new(1, -166, 0, 0),
			Size = UDim2.new(0, 76, 1, 0),
			TextSize = 14,
			TextColor3 = if isSoldOut then Panel.DangerColor else Panel.MutedColor,
			TextXAlignment = Enum.TextXAlignment.Right,
		}, row)
		Panel.createLabel({
			Text = formatMoney(goods.Price),
			Position = UDim2.new(1, -84, 0, 0),
			Size = UDim2.new(0, 72, 1, 0),
			TextSize = 18,
			TextColor3 = Panel.MoneyColor,
			Font = Panel.BoldFont,
			TextXAlignment = Enum.TextXAlignment.Right,
		}, row)
		row.Activated:Connect(function()
			if selectedId ~= id then
				selectedId, amount = id, 1
				render()
			end
		end)
	end

	-- The categories the shop has, each with its cheapest item.
	local function getCategories(): { { Name: string, FirstId: string } }
		local found = {}
		if not offer then
			return found
		end
		for _, name in CATEGORIES do
			local firstId, lowest = nil :: string?, math.huge
			for id, goods in offer.Goods :: { [string]: ShopTypes.Goods } do
				local item = ItemCatalog.Items[id]
				if item and item.Category == name and goods.Price < lowest then
					firstId, lowest = id, goods.Price
				end
			end
			if firstId then
				table.insert(found, { Name = name, FirstId = firstId })
			end
		end
		return found
	end

	local function showCategory(entry: { Name: string, FirstId: string })
		category, selectedId, amount = entry.Name, entry.FirstId, 1
		list.CanvasPosition = Vector2.zero
		render()
	end

	render = function()
		local selected = GuiService.SelectedObject
		local selectedName = selected and selected:IsDescendantOf(root) and selected.Name
		tabs:ClearAllChildren()
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local categories = getCategories()
		local width = (LIST_WIDTH - GAP * (#CATEGORIES - 1)) / #CATEGORIES
		for index, entry in categories do
			local tab = Panel.createButton(entry.Name, UDim2.fromOffset(width, TAB_HEIGHT), tabs)
			tab.Name = `Tab{entry.Name}`
			tab.Position = UDim2.fromOffset((index - 1) * (width + GAP), 0)
			tab.BackgroundColor3 = if entry.Name == category
				then Panel.SelectedColor
				else Panel.TileColor
			tab.Activated:Connect(function()
				showCategory(entry)
			end)
		end
		if offer then
			for id, goods in offer.Goods :: { [string]: ShopTypes.Goods } do
				local item = ItemCatalog.Items[id]
				if item and item.Category == category then
					addRow(id, item, goods)
				end
			end
			sellerLabel.Text = if offer.Seller then `Run by {offer.Seller}` else "Open for business"
		end
		renderCard()
		if selectedName then
			GuiService.SelectedObject = (
				root:FindFirstChild(selectedName, true) or panel.CloseButton
			) :: GuiObject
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
	buyButton.Activated:Connect(function()
		local goods = getGoods()
		if goods then
			ShopClientService:Buy(selectedId, amount, goods.Price)
		end
	end)
	CurrencyClientService:ObserveChanged(function()
		local account = CurrencyClientService:GetAccount()
		balanceLabel.Text =
			`Cash {Panel.tint(formatMoney(account.Cash), Panel.MoneyColor)}\nBank {Panel.tint(
				formatMoney(account.Bank),
				Panel.MoneyColor
			)}`
	end)
	ShopClientService:ObserveOpened(function(name, newOffer, position, distance)
		title.Text = `🏪 {name}`
		offer = newOffer
		local categories = getCategories()
		if categories[1] then
			showCategory(categories[1])
		end
		panel:Open(buyButton, { Position = position, Distance = distance })
	end)
	ShopClientService:ObserveChanged(function(newOffer)
		offer = newOffer
		if offer then
			render()
		else
			panel:Close()
		end
	end)
end

function Module:Init()
	task.spawn(buildAsync)
end

return Module

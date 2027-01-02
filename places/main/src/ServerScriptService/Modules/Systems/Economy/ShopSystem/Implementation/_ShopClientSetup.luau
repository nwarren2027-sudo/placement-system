--!strict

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
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const PANEL_SIZE = Vector2.new(520, 364)

local Module = {}

local function buildAsync()
	local panel = Panel.newAsync("Shop", PANEL_SIZE)
	local title = Panel.createLabel({
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.new(1, -80, 0, 28),
		TextSize = 20,
		Font = Panel.BoldFont,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, panel.Root)
	local balanceLabel = Panel.createLabel({
		RichText = true,
		Position = UDim2.fromOffset(16, 34),
		Size = UDim2.new(1, -80, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
	}, panel.Root)
	local list = Panel.createList(
		UDim2.fromOffset(12, 62),
		UDim2.fromOffset(PANEL_SIZE.X - 24, PANEL_SIZE.Y - 74),
		panel.Root
	)
	Panel.create("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, list)

	local function addRow(id: string, price: number): TextButton?
		local item = ItemCatalog.Items[id]
		if not item then
			return nil
		end
		local row = Panel.createCard({
			Size = UDim2.new(1, -10, 0, 66),
			-- Cheapest first.
			LayoutOrder = price,
		}, list)
		ItemModels.createView(id, UDim2.fromOffset(62, 62), row)
		Panel.createLabel({
			Text = item.Name,
			Position = UDim2.fromOffset(74, 8),
			Size = UDim2.new(1, -190, 0, 20),
			TextSize = 17,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)
		Panel.createLabel({
			Text = item.Description,
			Position = UDim2.fromOffset(74, 28),
			Size = UDim2.new(1, -190, 0, 32),
			TextSize = 14,
			TextColor3 = Panel.MutedColor,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		}, row)
		local buyButton =
			Panel.createButton(`Buy {formatMoney(price)}`, UDim2.fromOffset(100, 46), row)
		buyButton.AnchorPoint = Vector2.new(1, 0.5)
		buyButton.Position = UDim2.new(1, -10, 0.5, 0)
		buyButton.Activated:Connect(function()
			ShopClientService:Buy(id)
		end)
		return buyButton
	end

	CurrencyClientService:ObserveChanged(function()
		local account = CurrencyClientService:GetAccount()
		balanceLabel.Text =
			`Cash {Panel.tint(formatMoney(account.Cash), Panel.MoneyColor)}      Bank {formatMoney(
				account.Bank
			)}`
	end)
	ShopClientService:ObserveOpened(function(name, prices, position, distance)
		title.Text = name
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local firstButton = nil :: TextButton?
		local lowestPrice = math.huge
		for id, price in prices do
			local button = addRow(id, price)
			if button and price < lowestPrice then
				firstButton, lowestPrice = button, price
			end
		end
		panel:Open(firstButton, { Position = position, Distance = distance })
	end)
end

function Module:Init()
	task.spawn(buildAsync)
end

return Module

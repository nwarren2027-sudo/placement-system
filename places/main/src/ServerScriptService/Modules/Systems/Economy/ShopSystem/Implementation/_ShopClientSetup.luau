--!strict

const CurrencyClientService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyClientService"
)
const GoodsView = require("./GoodsView")
const ItemCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemCatalog"
)
const NoticeClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NoticeClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const RobberyClientService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/RobberySystem/SystemPackage/RobberyClientService"
)
const ShopClientService = require("../SystemPackage/ShopClientService")
const ShopTypes = require("../SystemPackage/ShopTypes")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const CATEGORIES = { "Gear", "Food", "Drinks", "Supplies" }

local Module = {}

local function buildAsync()
	local panel = Panel.newAsync("Shop", GoodsView.PanelSize)
	local root = panel.Root
	local left = Enum.TextXAlignment.Left
	local title = Panel.createLabel({
		Position = UDim2.fromOffset(16, 6),
		Size = UDim2.fromOffset(302, 26),
		TextSize = 20,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Panel.BoldFont,
		TextXAlignment = left,
	}, root)
	local sellerLabel = Panel.createLabel({
		Position = UDim2.fromOffset(16, 31),
		Size = UDim2.fromOffset(302, 20),
		TextSize = 15,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Panel.MutedColor,
		TextXAlignment = left,
	}, root)
	local balanceLabel = Panel.createLabel({
		RichText = true,
		Position = UDim2.fromOffset(426, 6),
		Size = UDim2.fromOffset(166, 46),
		TextXAlignment = Enum.TextXAlignment.Right,
	}, root)
	local robButton = Panel.createButton("🎭 Rob", UDim2.fromOffset(96, 44), root)
	robButton.Position = UDim2.fromOffset(326, 8)
	robButton.BackgroundColor3 = Panel.TileColor
	robButton.Activated:Connect(function()
		if robButton.Text ~= "Sure?" then
			NoticeClientService:Show(
				"🎭 Everyone hears the alarm, and others can fight you until you get away."
			)
		end
		Panel.confirm(robButton, "Sure?", function()
			RobberyClientService:Begin()
		end)
	end)
	local offer = nil :: ShopTypes.Offer?
	local category = ""
	local render: () -> ()
	local view: GoodsView.View = GoodsView.create(root, {
		OnTab = function(name)
			category = name
			render()
		end,
		OnPressed = function(itemId, amount, price)
			ShopClientService:Buy(itemId, amount, price)
		end,
	})

	render = function()
		if not offer then
			return
		end
		local rows = {} :: { [string]: { GoodsView.Row } }
		for id, goods in offer.Goods :: { [string]: ShopTypes.Goods } do
			local item = ItemCatalog.Items[id]
			if item then
				local group = rows[item.Category] or {}
				rows[item.Category] = group
				local stock = goods.Left
				table.insert(group, {
					Id = id,
					Price = goods.Price,
					Most = math.min(stock or ShopTypes.MaxAmount, ShopTypes.MaxAmount),
					Note = if stock and stock <= ShopTypes.MaxAmount then `{stock} left` else nil,
				})
			end
		end
		local tabs = {}
		for _, name in CATEGORIES do
			if rows[name] then
				table.insert(tabs, name)
				table.sort(rows[name], function(first, second)
					return first.Price < second.Price
				end)
			end
		end
		category = if rows[category] then category else tabs[1]
		sellerLabel.Text = if offer.Seller then `Run by {offer.Seller}` else "Open for business"
		view.Show({
			Tabs = tabs,
			Tab = category,
			Action = "🛒  Buy",
			Rows = rows[category],
		})
	end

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
		category = ""
		view.Reset()
		render()
		panel:Open(view.Button, { Position = position, Distance = distance })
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

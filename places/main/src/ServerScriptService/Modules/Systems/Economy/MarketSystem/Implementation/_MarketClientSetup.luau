--!strict

const GoodsView =
	require("@game/ServerScriptService/Modules/Systems/Economy/ShopSystem/Implementation/GoodsView")
const InventoryClientService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/SystemPackage/InventoryClientService"
)
const MarketCatalog = require("./MarketCatalog")
const MarketClientService = require("../SystemPackage/MarketClientService")
const MarketTypes = require("../SystemPackage/MarketTypes")
const NavigationClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NavigationClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PhoneClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/PhoneClientService"
)
const ItemCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemCatalog"
)

const TABS = { "Buy", "Sell", "Work" }

local Module = {}

local function formatTime(seconds: number): string
	return `{math.floor(seconds / 60)}:{string.format("%02d", math.floor(seconds % 60))}`
end

local function buildAsync()
	local panel = Panel.newAsync("Market", GoodsView.PanelSize)
	local root = panel.Root
	local function addLabel(x: number, y: number, width: number, properties: { [string]: any })
		local label = Panel.createLabel(properties, root)
		label.Position = UDim2.fromOffset(x, y)
		label.Size = UDim2.fromOffset(width, 24)
		label.TextWrapped = false
		return label
	end
	local left, right = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
	local title = addLabel(16, 6, 330, {
		TextSize = 20,
		Font = Panel.BoldFont,
		TextXAlignment = left,
	})
	local subtitle = addLabel(16, 30, 330, {
		TextSize = 15,
		TextColor3 = Panel.MutedColor,
		TextXAlignment = left,
	})
	local heatLabel = addLabel(350, 6, 242, { RichText = true, TextXAlignment = right })
	local riskLabel = addLabel(350, 29, 242, { RichText = true, TextXAlignment = right })

	local state = nil :: MarketTypes.View?
	local tab = "Buy"
	local render: () -> ()
	local view: GoodsView.View = GoodsView.create(root, {
		OnTab = function(name)
			tab = name
			render()
		end,
		OnPressed = function(itemId, amount, price)
			MarketClientService:Deal(if tab == "Sell" then "Sell" else "Buy", itemId, amount, price)
		end,
	})
	local work = Panel.createCard({
		Position = UDim2.fromOffset(12, GoodsView.ListTop),
		Size = UDim2.new(1, -24, 1, -GoodsView.ListTop - 12),
		Visible = false,
	}, root)
	Panel.createLabel({
		Text = "🌙  Quiet Pickup",
		Position = UDim2.fromOffset(16, 12),
		Size = UDim2.new(1, -32, 0, 26),
		TextSize = 20,
		Font = Panel.BoldFont,
		TextXAlignment = left,
	}, work)
	Panel.createLabel({
		Text = "Three stashes are hidden in dumpsters and under benches. Search them all, and keep what you find. Then sell it to a contact who buys it.",
		Position = UDim2.fromOffset(16, 42),
		Size = UDim2.new(1, -32, 0, 64),
		TextSize = 17,
		TextColor3 = Panel.MutedColor,
		TextXAlignment = left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, work)
	local startButton = Panel.createButton("Start", UDim2.fromOffset(260, 54), work)
	startButton.Name = "StartPickup"
	startButton.Position = UDim2.fromOffset(16, 120)

	local function updateTimes()
		if not state then
			return
		end
		local now = workspace:GetServerTimeNow()
		local contact = MarketCatalog.Contacts[state.ContactId]
		local wait = state.NextPickupAt - now
		subtitle.Text =
			`{contact.Area}. New prices in {formatTime(math.max(0, state.NewPricesAt - now))}`
		startButton.Text = if wait > 0 then `Ready in {formatTime(wait)}` else "Start"
		startButton.BackgroundColor3 = if wait > 0 then Panel.OffColor else Panel.AccentColor
	end

	render = function()
		if not state then
			return
		end
		local contact = MarketCatalog.Contacts[state.ContactId]
		title.Text = `🌙 {contact.Name}`
		local heatColor = if state.Heat >= 50 then Panel.DangerColor else Panel.MoneyColor
		heatLabel.Text = `🔥 Heat {Panel.tint(`{state.Heat}%`, heatColor)}`
		riskLabel.Text = `Trap risk {Panel.tint(`{math.round(state.Risk * 100)}%`, heatColor)}`
		updateTimes()
		local items = InventoryClientService:GetInventory().Items
		local isSelling = tab == "Sell"
		local rows = {} :: { GoodsView.Row }
		local listed: { MarketTypes.Row } = if isSelling then state.Buying else state.Selling
		for _, row in listed do
			local held = items[row.Id] or 0
			table.insert(rows, {
				Id = row.Id,
				Price = row.Price,
				Most = if isSelling then math.min(row.Left, held) else row.Left,
				Note = if isSelling then `You have {held}` else `{row.Left} left`,
				OffText = if row.Left < 1
					then "Come back later"
					elseif isSelling then "None in bag"
					else nil,
			})
		end
		table.sort(rows, function(first, second)
			return first.Price < second.Price
		end)
		view.SetListVisible(tab ~= "Work")
		work.Visible = tab == "Work"
		view.Show({
			Tabs = TABS,
			Tab = tab,
			Action = if isSelling then "🏷  Sell" else "🌙  Buy",
			Rows = rows,
		})
	end

	startButton.Activated:Connect(function()
		if state and state.NextPickupAt <= workspace:GetServerTimeNow() then
			MarketClientService:StartPickup()
			panel:Close()
		end
	end)
	MarketClientService:ObserveOpened(function(newState, position, distance)
		state, tab = newState, "Buy"
		view.Reset()
		render()
		panel:Open(view.Button, { Position = position, Distance = distance })
	end)
	MarketClientService:ObserveChanged(function(newState)
		state = newState
		render()
	end)
	InventoryClientService:ObserveChanged(function()
		if panel:IsOpen() then
			render()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			if panel:IsOpen() then
				updateTimes()
			end
		end
	end)
end

local function addPhoneApp()
	PhoneClientService:AddApp({
		Name = "Contacts",
		Icon = "🌙",
		Order = 3.7,
		Render = function(page)
			for id, contact in MarketCatalog.Contacts do
				local item = ItemCatalog.Items[contact.Sells[1]]
				Panel.createRow(
					page,
					contact.Order,
					contact.Name,
					`Sells {item and string.lower(item.Name) or id}. {contact.Area}`,
					{
						{
							Text = "Show me",
							OnPressed = function()
								NavigationClientService:SetWaypoint({
									Name = contact.Name,
									Position = Vector2.new(contact.Position.X, contact.Position.Z),
								})
							end,
						},
					}
				)
			end
		end,
	})
end

function Module:Init()
	task.spawn(buildAsync)
	addPhoneApp()
end

return Module

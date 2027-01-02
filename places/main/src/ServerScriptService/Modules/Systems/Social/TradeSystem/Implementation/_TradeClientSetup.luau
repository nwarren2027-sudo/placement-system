--!strict

const Players = game:GetService("Players")

const CurrencyClientService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyClientService"
)
const InventoryClientService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/SystemPackage/InventoryClientService"
)
const ItemCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemCatalog"
)
const ItemModels = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemModels"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PhoneClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/PhoneClientService"
)
const TradeClientService = require("../SystemPackage/TradeClientService")
const TradeTypes = require("../SystemPackage/TradeTypes")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const PANEL_SIZE = Vector2.new(660, 380)
const MARGIN, TOP = 12, 66
const CARD_WIDTH, CARD_HEIGHT = 314, 236
const ROW_HEIGHT = 48
const APP_NAME = "Trade"
-- How long someone who asked stays marked in the phone app.
const ASK_SECONDS = 30

local Module = {}

local me = Players.LocalPlayer

local function buildAsync()
	local panel = Panel.newAsync("Trade", PANEL_SIZE)
	local root = panel.Root
	local left = Enum.TextXAlignment.Left
	local title = Panel.createLabel({
		Text = "🤝  Trade",
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.fromOffset(500, 44),
		TextSize = 22,
		Font = Panel.BoldFont,
		TextXAlignment = left,
	}, root)

	type Side = { Title: TextLabel, State: TextLabel, List: ScrollingFrame }
	local function createSide(x: number): (Side, Frame)
		local card = Panel.createCard({
			Position = UDim2.fromOffset(x, TOP),
			Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT),
		}, root)
		local name = Panel.createLabel({
			Position = UDim2.fromOffset(12, 6),
			Size = UDim2.new(1, -124, 0, 26),
			TextSize = 18,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Font = Panel.BoldFont,
			TextXAlignment = left,
		}, card)
		local state = Panel.createLabel({
			Position = UDim2.new(1, -116, 0, 6),
			Size = UDim2.fromOffset(104, 26),
			TextXAlignment = Enum.TextXAlignment.Right,
		}, card)
		local list = Panel.createList(UDim2.fromOffset(8, 86), UDim2.new(1, -12, 1, -94), card)
		Panel.create("UIListLayout", {
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.Name,
		}, list)
		return { Title = name, State = state, List = list }, card
	end
	local mine, myCard = createSide(MARGIN)
	local theirs, theirCard = createSide(MARGIN * 2 + CARD_WIDTH - 4)
	local cashBox = Panel.create("TextBox", {
		Name = "Cash",
		Position = UDim2.fromOffset(8, 36),
		Size = UDim2.new(1, -18, 0, 44),
		BackgroundColor3 = Panel.PanelColor,
		TextColor3 = Panel.MoneyColor,
		PlaceholderText = "Add cash",
		PlaceholderColor3 = Panel.MutedColor,
		TextSize = 18,
		Font = Panel.BoldFont,
		ClearTextOnFocus = true,
		Text = "",
	}, myCard) :: TextBox
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, cashBox)
	Panel.create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		Color = Panel.BorderColor,
	}, cashBox)
	local theirCash = Panel.createLabel({
		Position = UDim2.fromOffset(12, 36),
		Size = UDim2.new(1, -24, 0, 44),
		TextSize = 20,
		TextColor3 = Panel.MoneyColor,
		Font = Panel.BoldFont,
		TextXAlignment = left,
	}, theirCard)
	local cancelButton = Panel.createButton("Cancel", UDim2.fromOffset(200, 54), root)
	cancelButton.Position = UDim2.fromOffset(MARGIN, TOP + CARD_HEIGHT + 10)
	cancelButton.BackgroundColor3 = Panel.DangerColor
	local mainButton = Panel.createButton("", UDim2.fromOffset(426, 54), root)
	mainButton.Position = UDim2.fromOffset(MARGIN + 210, TOP + CARD_HEIGHT + 10)
	mainButton.TextSize = 20

	local view = nil :: TradeTypes.View?

	local function offer(cash: number, items: { [string]: number })
		TradeClientService:Offer({ Cash = cash, Items = items })
	end

	local function addItem(
		side: Side,
		id: string,
		text: string,
		buttons: { { Text: string, Change: number } }
	)
		local item = ItemCatalog.Items[id]
		if not item then
			return
		end
		local row = Panel.createCard({
			Name = item.Name,
			Size = UDim2.new(1, -10, 0, ROW_HEIGHT),
			BackgroundColor3 = Panel.PanelColor,
		}, side.List)
		ItemModels.createView(id, UDim2.fromOffset(ROW_HEIGHT, ROW_HEIGHT), row)
		for line, words in { item.Name, text } do
			Panel.createLabel({
				Text = words,
				Position = UDim2.fromOffset(54, if line == 1 then 4 else 24),
				Size = UDim2.new(1, -58 - #buttons * 50, 0, 20),
				TextSize = if line == 1 then 16 else 14,
				TextColor3 = if line == 1 then Panel.TextColor else Panel.MutedColor,
				TextWrapped = false,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextXAlignment = left,
			}, row)
		end
		for index, entry in buttons do
			local button = Panel.createButton(entry.Text, UDim2.fromOffset(46, 44), row)
			button.Position = UDim2.new(1, -2 - (#buttons - index + 1) * 48, 0, 2)
			button.BackgroundColor3 = Panel.TileColor
			button.TextSize = 24
			button.Activated:Connect(function()
				if view then
					local items: { [string]: number? } = table.clone(view.Mine.Offer.Items) :: any
					local amount = (items[id] or 0) + entry.Change
					items[id] = if amount > 0 then amount else nil
					offer(view.Mine.Offer.Cash, items :: { [string]: number })
				end
			end)
		end
	end

	local function setState(side: Side, name: string, state: TradeTypes.Side)
		side.Title.Text = name
		side.State.Text = if state.IsConfirmed
			then "Confirmed"
			elseif state.IsReady then "Ready"
			else "Choosing"
		side.State.TextColor3 = if state.IsReady then Panel.AccentColor else Panel.MutedColor
	end

	local function render()
		if not view then
			return
		end
		title.Text = `🤝  Trade with {view.OtherName}`
		setState(mine, "You give", view.Mine)
		setState(theirs, "You get", view.Theirs)
		local myScroll = mine.List.CanvasPosition
		for _, side in { mine, theirs } do
			for _, child in side.List:GetChildren() do
				if child:IsA("GuiObject") then
					child:Destroy()
				end
			end
		end
		if not cashBox:IsFocused() then
			cashBox.Text = if view.Mine.Offer.Cash > 0
				then formatMoney(view.Mine.Offer.Cash)
				else ""
		end
		theirCash.Text = formatMoney(view.Theirs.Offer.Cash)
		for id, held in InventoryClientService:GetInventory().Items :: { [string]: number } do
			local given = view.Mine.Offer.Items[id] or 0
			local buttons = {}
			if given > 0 then
				table.insert(buttons, { Text = "−", Change = -1 })
			end
			if given < held then
				table.insert(buttons, { Text = "+", Change = 1 })
			end
			addItem(mine, id, `Give {given} of {held}`, buttons)
		end
		for id, amount in view.Theirs.Offer.Items do
			addItem(theirs, id, `x{amount}`, {})
		end
		mine.List.CanvasPosition = myScroll
		local isBothReady = view.Mine.IsReady and view.Theirs.IsReady
		mainButton.Text = if view.Mine.IsConfirmed
			then `Waiting for {view.OtherName}`
			elseif isBothReady then "✓  Confirm trade"
			elseif view.Mine.IsReady then "Not ready"
			else "✓  Ready"
		mainButton.BackgroundColor3 = if view.Mine.IsConfirmed
			then Panel.OffColor
			elseif view.Mine.IsReady and not isBothReady then Panel.TileColor
			else Panel.AccentColor
	end

	mainButton.Activated:Connect(function()
		if not view or view.Mine.IsConfirmed then
			return
		end
		local isBothReady = view.Mine.IsReady and view.Theirs.IsReady
		TradeClientService:Answer(
			if isBothReady then "Confirm" elseif view.Mine.IsReady then "Unready" else "Ready",
			view.Version
		)
	end)
	cancelButton.Activated:Connect(function()
		panel:Close()
	end)
	cashBox.FocusLost:Connect(function()
		if view then
			local digits = string.gsub(cashBox.Text, "%D", "")
			local cash = math.min(tonumber(digits) or 0, CurrencyClientService:GetAccount().Cash)
			offer(cash, view.Mine.Offer.Items)
		end
	end)
	panel.OnClosed = function()
		-- Closing the screen any way at all stops the trade.
		if view then
			view = nil
			TradeClientService:Cancel()
		end
	end
	TradeClientService:ObserveChanged(function(newView)
		local wasOpen = view ~= nil
		view = newView
		if not newView then
			panel:Close()
		else
			render()
			if not wasOpen then
				panel:Open(mainButton)
			end
		end
	end)
end

local function addPhoneApp()
	local askedAt = {} :: { [Player]: number? }
	TradeClientService:ObserveAsked(function(from)
		askedAt[from] = os.clock()
		PhoneClientService:Refresh(APP_NAME)
	end)
	PhoneClientService:AddApp({
		Name = APP_NAME,
		Icon = "🤝",
		Order = 3.8,
		Render = function(page)
			local myPosition = me.Character and me.Character:GetPivot().Position
			local order = 0
			for _, other in Players:GetPlayers() do
				local position = other.Character and other.Character:GetPivot().Position
				if
					other == me
					or not myPosition
					or not position
					or (position - myPosition).Magnitude > TradeTypes.AskDistance
				then
					continue
				end
				order += 1
				local asked = askedAt[other]
				local isAsking = asked ~= nil and os.clock() - asked < ASK_SECONDS
				Panel.createRow(
					page,
					order,
					other.DisplayName,
					if isAsking then "Wants to trade with you" else "Next to you",
					{
						{
							Text = if isAsking then "Accept" else "Ask",
							OnPressed = function()
								askedAt[other] = nil
								TradeClientService:Ask(other)
							end,
						},
					}
				)
			end
			if order == 0 then
				Panel.createRow(page, 1, "Nobody is next to you", "Stand by someone to trade", {})
			end
		end,
	})
end

function Module:Init()
	task.spawn(buildAsync)
	addPhoneApp()
end

return Module

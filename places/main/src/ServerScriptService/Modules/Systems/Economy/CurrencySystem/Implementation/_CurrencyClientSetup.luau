--!strict

const Players = game:GetService("Players")

const CurrencyClientService = require("../SystemPackage/CurrencyClientService")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

type Tab = "Deposit" | "Withdraw" | "Send"

const PANEL_SIZE = Vector2.new(560, 364)
const TABS: { Tab } = { "Deposit", "Withdraw", "Send" }
const QUICK_AMOUNTS = { 50, 250, 1000 }

local Module = {}

local tab = "Deposit" :: Tab
local receiver = nil :: Player?

local function buildAsync()
	local panel = Panel.newAsync("Atm", PANEL_SIZE)
	local root = panel.Root
	local tabButtons = {} :: { [Tab]: TextButton }
	for index, name in TABS do
		local button = Panel.createButton(name, UDim2.fromOffset(120, 44), root)
		button.Position = UDim2.fromOffset(12 + (index - 1) * 128, 8)
		tabButtons[name :: Tab] = button
	end
	local balanceLabel = Panel.createLabel({
		RichText = true,
		Position = UDim2.fromOffset(12, 58),
		Size = UDim2.new(1, -24, 0, 30),
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)

	local amountBox = Panel.create("TextBox", {
		Position = UDim2.fromOffset(12, 94),
		Size = UDim2.fromOffset(250, 48),
		BackgroundColor3 = Panel.TileColor,
		TextColor3 = Panel.TextColor,
		PlaceholderColor3 = Panel.MutedColor,
		PlaceholderText = "Amount",
		Text = "",
		TextSize = 20,
		Font = Panel.BoldFont,
		ClearTextOnFocus = true,
	}, root)
	Panel.create("UICorner", {}, amountBox)
	Panel.create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = Panel.BorderColor,
	}, amountBox)
	local confirmButton = Panel.createButton("", UDim2.fromOffset(250, 52), root)
	confirmButton.Position = UDim2.fromOffset(12, 254)
	local listTitle = Panel.createLabel({
		Position = UDim2.fromOffset(278, 94),
		Size = UDim2.fromOffset(270, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
	local list = Panel.createList(
		UDim2.fromOffset(278, 122),
		UDim2.fromOffset(270, PANEL_SIZE.Y - 134),
		root
	)
	Panel.create("UIListLayout", {
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, list)

	local function getAmount(): number?
		-- Players type "$1,000" as readily as "1000".
		local amount = tonumber((string.gsub(amountBox.Text, "[$,%s]", "")))
		return if amount and amount >= 1 and amount % 1 == 0 and amount <= 1e9 then amount else nil
	end

	local function renderConfirm()
		local amount = getAmount()
		local isReady = amount ~= nil and (tab ~= "Send" or receiver ~= nil)
		confirmButton.Text = if not amount
			then "Enter an amount"
			elseif tab ~= "Send" then `{tab} {formatMoney(amount)}`
			elseif receiver then `Send {formatMoney(amount)} to {receiver.DisplayName}`
			else "Choose who to send to"
		confirmButton.BackgroundColor3 = if isReady then Panel.AccentColor else Panel.OffColor
	end

	local function addHistory()
		local history = CurrencyClientService:GetAccount().History
		for index = #history, 1, -1 do
			local entry = history[index]
			local row = Panel.createLabel({
				Text = entry.Text,
				Size = UDim2.new(1, -10, 0, 22),
				LayoutOrder = #history - index,
				TextWrapped = false,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, list)
			local sign = if entry.Amount > 0 then "+" else ""
			local amountLabel = Panel.createLabel({
				Text = `{sign}{formatMoney(entry.Amount)}`,
				Size = UDim2.fromScale(0.35, 1),
				Position = UDim2.fromScale(0.65, 0),
				TextColor3 = if entry.Amount > 0 then Panel.AccentColor else Panel.DangerColor,
				TextXAlignment = Enum.TextXAlignment.Right,
			}, row)
			amountLabel.Name = "Amount"
		end
	end

	local render: () -> ()
	local function addPlayers()
		for _, player in Players:GetPlayers() do
			if player == Players.LocalPlayer then
				continue
			end
			local row = Panel.createButton(player.DisplayName, UDim2.new(1, -10, 0, 44), list)
			row.BackgroundColor3 = if player == receiver
				then Panel.SelectedColor
				else Panel.TileColor
			row.Activated:Connect(function()
				receiver = player
				render()
			end)
		end
	end

	function render()
		if not panel:IsOpen() then
			return
		end
		if receiver and receiver.Parent ~= Players then
			receiver = nil
		end
		local account = CurrencyClientService:GetAccount()
		balanceLabel.Text =
			`Cash {Panel.tint(formatMoney(account.Cash), Panel.MoneyColor)}      Bank {formatMoney(
				account.Bank
			)}`
		for name, button in tabButtons do
			button.BackgroundColor3 = if name == tab then Panel.AccentColor else Panel.TileColor
		end
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		if tab == "Send" then
			listTitle.Text = if #Players:GetPlayers() > 1
				then "Send to"
				else "No one else is here right now."
			addPlayers()
		else
			listTitle.Text = if #account.History > 0 then "Recent activity" else "No activity yet."
			addHistory()
		end
		renderConfirm()
	end

	for index = 1, 4 do
		local amount = QUICK_AMOUNTS[index]
		local button = Panel.createButton(
			if amount then formatMoney(amount) else "All",
			UDim2.fromOffset(121, 44),
			root
		)
		button.BackgroundColor3 = Panel.TileColor
		button.Position = UDim2.fromOffset(12 + (index - 1) % 2 * 129, 150 + (index - 1) // 2 * 52)
		button.Activated:Connect(function()
			local account = CurrencyClientService:GetAccount()
			local all = if tab == "Deposit" then account.Cash else account.Bank
			amountBox.Text = tostring(amount or all)
		end)
	end
	for name, button in tabButtons do
		button.Activated:Connect(function()
			tab = name
			render()
		end)
	end
	amountBox:GetPropertyChangedSignal("Text"):Connect(renderConfirm)
	confirmButton.Activated:Connect(function()
		local amount = getAmount()
		if not amount or (tab == "Send" and not receiver) then
			return
		end
		if tab == "Send" then
			CurrencyClientService:Request("Transfer", amount, receiver)
		else
			CurrencyClientService:Request(
				if tab == "Deposit" then "Deposit" else "Withdraw",
				amount
			)
		end
		-- An empty box stops a second press from repeating the payment.
		amountBox.Text = ""
	end)

	Players.PlayerAdded:Connect(render)
	Players.PlayerRemoving:Connect(function()
		task.defer(render)
	end)
	CurrencyClientService:ObserveChanged(render)
	CurrencyClientService:ObserveAtmOpened(function(position, distance)
		amountBox.Text = ""
		receiver = nil
		panel:Open(tabButtons["Deposit" :: Tab], { Position = position, Distance = distance })
		render()
	end)
end

function Module:Init()
	task.spawn(buildAsync)
end

return Module

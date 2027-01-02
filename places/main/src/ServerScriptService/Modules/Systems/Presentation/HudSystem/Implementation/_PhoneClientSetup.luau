--!strict

const CurrencyClientService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyClientService"
)
const HudClientService = require("../SystemPackage/HudClientService")
const NoticeClientService = require("../SystemPackage/NoticeClientService")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PhoneClientService = require("../SystemPackage/PhoneClientService")
const SettingsClientService = require(
	"@game/ServerScriptService/Modules/Systems/Core/SettingsSystem/SystemPackage/SettingsClientService"
)
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

local Module = {}

local function addRow(page: Instance, order: number, text: string, value: string)
	local row = Panel.createLabel({
		Text = text,
		Size = UDim2.new(1, -10, 0, 26),
		LayoutOrder = order,
		TextSize = 16,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, page)
	Panel.createLabel({
		Text = value,
		Size = UDim2.fromScale(0.35, 1),
		Position = UDim2.fromScale(0.65, 0),
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, row)
end

local function addBankApp()
	PhoneClientService:AddApp({
		Name = "Bank",
		Icon = "🏦",
		Order = 2,
		Render = function(page)
			local account = CurrencyClientService:GetAccount()
			addRow(page, 1, "Cash on you", formatMoney(account.Cash))
			addRow(page, 2, "In the bank", formatMoney(account.Bank))
			addRow(page, 3, "Visit an ATM to move or send money.", "")
			for index, entry in account.History do
				local sign = if entry.Amount > 0 then "+" else ""
				addRow(page, 100 - index, entry.Text, `{sign}{formatMoney(entry.Amount)}`)
			end
		end,
	})
	CurrencyClientService:ObserveChanged(function()
		PhoneClientService:Refresh("Bank")
	end)
end

local function addMessagesApp()
	PhoneClientService:AddApp({
		Name = "Messages",
		Icon = "🔔",
		Order = 4,
		Render = function(page)
			local recent = NoticeClientService:GetRecent()
			if #recent == 0 then
				addRow(page, 1, "No messages yet.", "")
			end
			for index, notice in recent do
				local minutes = (os.time() - notice.Time) // 60
				local age = if minutes < 1 then "now" else `{minutes} min ago`
				addRow(page, 100 - index, notice.Text, age)
			end
		end,
	})
	NoticeClientService:ObserveChanged(function()
		PhoneClientService:Refresh("Messages")
	end)
end

local function addSettingsApp()
	PhoneClientService:AddApp({
		Name = "Settings",
		Icon = "⚙",
		Order = 5,
		Render = function(page)
			for order, setting in SettingsClientService:GetSettings() do
				local row = Panel.create("Frame", {
					Size = UDim2.new(1, -10, 0, 48),
					BackgroundTransparency = 1,
					LayoutOrder = order,
				}, page)
				Panel.createLabel({
					Text = setting.Label,
					Size = UDim2.new(1, -170, 1, 0),
					TextSize = 17,
					TextXAlignment = Enum.TextXAlignment.Left,
				}, row)
				local option = SettingsClientService:Get(setting.Name)
				local button = Panel.createButton(option, UDim2.fromOffset(160, 44), row)
				button.Name = setting.Name
				button.BackgroundColor3 = Panel.TileColor
				button.Position = UDim2.new(1, -160, 0, 2)
				button.Activated:Connect(function()
					SettingsClientService:Cycle(setting.Name)
				end)
			end
		end,
	})
	SettingsClientService:ObserveChanged(function()
		PhoneClientService:Refresh("Settings")
	end)
end

function Module:Init()
	HudClientService:AddButton({
		Name = "Phone",
		Icon = "📱",
		Order = 1,
		Key = Enum.KeyCode.P,
		GamepadKey = Enum.KeyCode.DPadDown,
		OnPressed = function()
			PhoneClientService:Toggle()
		end,
	})
	addBankApp()
	addMessagesApp()
	addSettingsApp()
end

return Module

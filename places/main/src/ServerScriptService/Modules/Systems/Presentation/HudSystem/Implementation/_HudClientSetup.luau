--!strict

const Players = game:GetService("Players")
const StarterGui = game:GetService("StarterGui")

const CurrencyClientService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyClientService"
)
const HudClientService = require("../SystemPackage/HudClientService")
const MovementClientService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/MovementSystem/SystemPackage/MovementClientService"
)
const NoticeClientService = require("../SystemPackage/NoticeClientService")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const SettingsClientService = require(
	"@game/ServerScriptService/Modules/Systems/Core/SettingsSystem/SystemPackage/SettingsClientService"
)
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const HEALTH_COLOR = Color3.fromRGB(46, 150, 84)
const LOW_COLOR = Color3.fromRGB(200, 60, 50)
const STAMINA_COLOR = Color3.fromRGB(38, 110, 190)
const LOW_HEALTH = 0.3
const UPDATE_SECONDS = 1 / 20
const SIZES = { Small = 0.85, Normal = 1, Large = 1.25 } :: { [string]: number? }

local Module = {}

type SetBar = (fraction: number, text: string, color: Color3) -> ()

local function createBar(icon: string, order: number, parent: Instance): SetBar
	local back = Panel.create("Frame", {
		Size = UDim2.fromOffset(112, 20),
		Position = UDim2.fromOffset(order * 120, 0),
		BackgroundColor3 = Panel.PanelColor,
		BackgroundTransparency = 0.25,
	}, parent)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, back)
	local fill = Panel.create("Frame", { Size = UDim2.fromScale(1, 1) }, back)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, fill)
	local label = Panel.createLabel({
		Size = UDim2.fromScale(1, 1),
		TextSize = 14,
		TextStrokeTransparency = 0.5,
	}, back)
	return function(fraction, text, color)
		fill.Size = UDim2.fromScale(fraction, 1)
		-- A sliver would show as a stray dot, because its corners are rounded.
		fill.Visible = fraction > 0.02
		fill.BackgroundColor3 = color
		label.Text = `{icon} {text}`
	end
end

local function showVitalsAsync()
	local cluster =
		HudClientService:CreateCluster("Vitals", Vector2.new(0.5, 1), Vector2.new(232, 20))
	local setHealth = createBar("❤", 0, cluster)
	local setStamina = createBar("⚡", 1, cluster)
	while true do
		local character = Players.LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local health = if humanoid then math.max(humanoid.Health, 0) else 0
		local fraction = if humanoid then health / math.max(humanoid.MaxHealth, 1) else 0
		setHealth(
			math.min(fraction, 1),
			-- Rounded up, so that 0 only ever means dead.
			tostring(math.ceil(health)),
			if fraction <= LOW_HEALTH then LOW_COLOR else HEALTH_COLOR
		)
		local stamina, isExhausted = MovementClientService:GetStamina()
		setStamina(
			stamina,
			if isExhausted then "Tired" else tostring(math.round(stamina * 100)),
			if isExhausted then LOW_COLOR else STAMINA_COLOR
		)
		task.wait(UPDATE_SECONDS)
	end
end

local function showMoney()
	-- Under the minimap and its area name.
	local cluster = HudClientService:CreateCluster(
		"Money",
		Vector2.new(1, 0),
		Vector2.new(134, 46),
		Vector2.new(0, 156)
	)
	cluster.BackgroundColor3 = Panel.PanelColor
	cluster.BackgroundTransparency = 0.25
	Panel.create("UICorner", {}, cluster)
	local labels = {}
	for index = 0, 1 do
		labels[index] = Panel.createLabel({
			Size = UDim2.new(1, -16, 0, 20),
			Position = UDim2.fromOffset(8, 3 + index * 20),
			TextWrapped = false,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, cluster)
	end
	CurrencyClientService:ObserveChanged(function()
		local account = CurrencyClientService:GetAccount()
		labels[0].Text = `💵 {formatMoney(account.Cash)}`
		labels[1].Text = `🏦 {formatMoney(account.Bank)}`
	end)
end

function Module:Init()
	-- The HUD has its own health bar, and the minimap sits where the player list would.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	SettingsClientService:ObserveChanged(function()
		HudClientService:SetSize(SIZES[SettingsClientService:Get("HudSize")] or 1)
		NoticeClientService.ShowSeconds = tonumber(
			string.match(SettingsClientService:Get("MessageTime"), "%d+")
		) or 6
	end)
	showMoney()
	task.spawn(showVitalsAsync)
end

return Module

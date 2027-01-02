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

const LOW_HEALTH = 0.3
const UPDATE_SECONDS = 1 / 20
const SIZES = { Small = 0.85, Normal = 1, Large = 1.25 } :: { [string]: number? }

const ROW_HEIGHT = 22
const ARMOR_COLOR = Color3.fromRGB(126, 200, 240)

local Module = {}

type SetBar = (fraction: number, text: string, color: Color3) -> ()

local function createBar(icon: string, order: number, parent: Instance): (SetBar, Frame)
	local row = Panel.create("Frame", {
		Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
		BackgroundTransparency = 1,
		LayoutOrder = order,
	}, parent)
	Panel.createLabel({
		Text = icon,
		Position = UDim2.fromOffset(6, 2),
		Size = UDim2.fromOffset(20, 18),
		TextSize = 14,
		TextWrapped = false,
	}, row)
	local label = Panel.createLabel({
		Position = UDim2.fromOffset(28, 2),
		Size = UDim2.fromOffset(36, 18),
		TextWrapped = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Panel.BoldFont,
	}, row)
	local back = Panel.create("Frame", {
		Position = UDim2.fromOffset(68, 6),
		Size = UDim2.new(1, -78, 0, 10),
		BackgroundColor3 = Panel.BorderColor,
	}, row)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 3) }, back)
	local fill = Panel.create("Frame", { Size = UDim2.fromScale(1, 1) }, back)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 3) }, fill)
	return function(fraction, text, color)
		fill.Size = UDim2.fromScale(fraction, 1)
		-- A sliver would show as a stray dot, because its corners are rounded.
		fill.Visible = fraction > 0.02
		fill.BackgroundColor3 = color
		label.Text = text
		label.TextColor3 = if color == Panel.DangerColor then color else Panel.TextColor
	end,
		row
end

-- A dark box, as everything on the HUD sits in.
local function addBacking(frame: Frame)
	frame.BackgroundColor3 = Panel.PanelColor
	frame.BackgroundTransparency = 0.12
	Panel.create("UICorner", {}, frame)
	Panel.create("UIStroke", { Color = Panel.BorderColor }, frame)
end

-- A soft red along the edges of the screen while the player is badly hurt.
local function createHurtFrame(): ScreenGui
	local gui = Panel.create("ScreenGui", {
		Name = "Hurt",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = -1,
		Enabled = false,
	})
	for index, corner in { Vector2.zero, Vector2.new(1, 0), Vector2.zero, Vector2.new(0, 1) } do
		local isSide = index <= 2
		local edge = Panel.create("Frame", {
			AnchorPoint = corner,
			Position = UDim2.fromScale(corner.X, corner.Y),
			Size = if isSide then UDim2.fromScale(0.16, 1) else UDim2.fromScale(1, 0.2),
			BackgroundColor3 = Panel.DangerColor,
			BorderSizePixel = 0,
		}, gui)
		local isFar = corner ~= Vector2.zero
		Panel.create("UIGradient", {
			Rotation = if isSide then 0 else 90,
			Transparency = if isFar then NumberSequence.new(1, 0.5) else NumberSequence.new(0.5, 1),
		}, edge)
	end
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

local function showVitalsAsync()
	local cluster = HudClientService:CreateCluster(
		"Vitals",
		Vector2.new(0, 1),
		Vector2.new(168, 54),
		nil,
		-- Under the minimap and its area name.
		{ Corner = Vector2.zero, Offset = Vector2.new(0, 150) }
	)
	addBacking(cluster)
	Panel.create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, cluster)
	Panel.create("UIPadding", { PaddingTop = UDim.new(0, 5) }, cluster)
	local setHealth = createBar("❤", 1, cluster)
	local setArmor, armorRow = createBar("🛡", 2, cluster)
	local setStamina = createBar("⚡", 3, cluster)
	local hurtFrame = createHurtFrame()
	while true do
		local character = Players.LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local health = if humanoid then math.max(humanoid.Health, 0) else 0
		local fraction = if humanoid then health / math.max(humanoid.MaxHealth, 1) else 0
		setHealth(
			math.min(fraction, 1),
			-- Rounded up, so that 0 only ever means dead.
			tostring(math.ceil(health)),
			if fraction <= LOW_HEALTH then Panel.DangerColor else Panel.AccentColor
		)
		local isHurt = health > 0 and fraction <= LOW_HEALTH
		if isHurt and not hurtFrame.Enabled then
			NoticeClientService:Show("❤ Low health. Get away and rest to recover.")
		end
		hurtFrame.Enabled = isHurt
		-- Shown only while the player wears some.
		local wholeArmor = (Players.LocalPlayer:GetAttribute("MaxArmor") or 0) :: number
		local armor = (Players.LocalPlayer:GetAttribute("Armor") or 0) :: number
		armorRow.Visible = wholeArmor > 0
		setArmor(armor / math.max(wholeArmor, 1), tostring(math.ceil(armor)), ARMOR_COLOR)
		cluster.Size = UDim2.fromOffset(168, if wholeArmor > 0 then 54 + ROW_HEIGHT else 54)
		local stamina, isExhausted = MovementClientService:GetStamina()
		setStamina(
			stamina,
			if isExhausted then "Tired" else tostring(math.round(stamina * 100)),
			if isExhausted then Panel.DangerColor else Panel.TextColor
		)
		task.wait(UPDATE_SECONDS)
	end
end

local function showMoney()
	local cluster = HudClientService:CreateCluster("Money", Vector2.new(1, 0), Vector2.new(152, 66))
	local labels = {}
	for index, icon in { "💵", "🏦" } do
		local row = Panel.create("Frame", {
			Size = UDim2.new(1, 0, 0, 31),
			Position = UDim2.fromOffset(0, (index - 1) * 35),
		}, cluster)
		addBacking(row)
		Panel.createLabel({
			Text = icon,
			Size = UDim2.fromOffset(34, 31),
			TextSize = 17,
		}, row)
		labels[index] = Panel.createLabel({
			Size = UDim2.new(1, -44, 1, 0),
			Position = UDim2.fromOffset(34, 0),
			TextSize = 18,
			TextWrapped = false,
			TextXAlignment = Enum.TextXAlignment.Right,
			Font = Panel.BoldFont,
		}, row)
	end
	labels[1].TextColor3 = Panel.MoneyColor
	CurrencyClientService:ObserveChanged(function()
		local account = CurrencyClientService:GetAccount()
		labels[1].Text = formatMoney(account.Cash)
		labels[2].Text = formatMoney(account.Bank)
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

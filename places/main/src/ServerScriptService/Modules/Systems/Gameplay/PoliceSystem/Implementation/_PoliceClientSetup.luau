--!strict

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")

const HudClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/HudClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const SIZE = Vector2.new(214, 78)
-- Under the player's money and the row of buttons.
const OFFSET = Vector2.new(0, 136)
const LEVELS = 3
const UPDATE_SECONDS = 0.1
-- Each lamp changes twice a second, which is slow enough for everyone to look at.
const FLASH_SECONDS = 0.5

local Module = {}

local function showAlertAsync()
	local player = Players.LocalPlayer
	local cluster = HudClientService:CreateCluster("Wanted", Vector2.new(1, 0), SIZE, OFFSET)
	cluster.Visible = false
	cluster.BackgroundColor3 = Panel.PanelColor
	cluster.BackgroundTransparency = 0.1
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 8) }, cluster)
	local stroke = Panel.create("UIStroke", { Color = Panel.DangerColor, Thickness = 1.5 }, cluster)
	local function addLabel(y: number, height: number, properties: { [string]: any }): TextLabel
		local label = Panel.createLabel(properties, cluster)
		label.Position = UDim2.fromOffset(10, y)
		label.Size = UDim2.new(1, -20, 0, height)
		label.TextXAlignment = Enum.TextXAlignment.Left
		return label
	end
	addLabel(6, 22, { Text = "🚨 WANTED", TextSize = 18, Font = Panel.BoldFont })
	local bars = {}
	for index = 1, LEVELS do
		local bar = Panel.create("Frame", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10 - (LEVELS - index) * 29, 0, 11),
			Size = UDim2.fromOffset(26, 12),
			BorderSizePixel = 0,
		}, cluster)
		Panel.create("UICorner", { CornerRadius = UDim.new(0, 4) }, bar)
		bars[index] = bar
	end
	local status = addLabel(31, 20, { TextSize = 15, RichText = true, Font = Panel.BoldFont })
	local hint = addLabel(52, 18, { TextSize = 14, TextColor3 = Panel.MutedColor })
	while true do
		task.wait(UPDATE_SECONDS)
		local level = player:GetAttribute("WantedLevel") or 0
		cluster.Visible = level > 0
		if level == 0 then
			continue
		end
		for index, bar in bars do
			bar.BackgroundColor3 = if index <= level then Panel.DangerColor else Panel.BorderColor
		end
		local dropsAt = player:GetAttribute("WantedDropsAt") or 0
		local left = math.max(math.ceil(dropsAt - workspace:GetServerTimeNow()), 0)
		if player:GetAttribute("WantedHeld") then
			status.Text = Panel.tint("✋ They have you!", Panel.DangerColor)
			hint.Text = "Break away now"
		elseif player:GetAttribute("WantedSeen") then
			status.Text = `👁 Status: {Panel.tint("Seen", Panel.DangerColor)}`
			hint.Text = "Get out of their sight"
		elseif player:GetAttribute("WantedComing") then
			status.Text = `🚔 Status: {Panel.tint("On their way", Panel.DangerColor)}`
			hint.Text = "Get away from here"
		else
			status.Text = `🏃 Status: {Panel.tint("Evading", Panel.AccentColor)}`
			hint.Text = `Stay hidden for {left} s`
		end
		stroke.Thickness = if player:GetAttribute("WantedHeld") then 3 else 1.5
	end
end

local function flashAsync()
	local isRed = false
	while true do
		task.wait(FLASH_SECONDS)
		isRed = not isRed
		for _, cruiser in CollectionService:GetTagged("PoliceCruiser") do
			local hasLights = cruiser:GetAttribute("HasLights") == true
			for _, name in { "RedLamp", "BlueLamp" } do
				local lamp = cruiser:FindFirstChild(name)
				local light = lamp and lamp:FindFirstChildOfClass("PointLight")
				if lamp and lamp:IsA("BasePart") and light then
					local isOn = hasLights and (name == "RedLamp") == isRed
					light.Enabled = isOn
					lamp.Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
				end
			end
		end
	end
end

function Module:Init()
	task.spawn(showAlertAsync)
	task.spawn(flashAsync)
end

return Module

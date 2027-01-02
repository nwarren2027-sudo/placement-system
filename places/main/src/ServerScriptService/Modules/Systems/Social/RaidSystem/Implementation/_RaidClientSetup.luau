--!strict

const Players = game:GetService("Players")

const GangClientService = require(
	"@game/ServerScriptService/Modules/Systems/Social/GangSystem/SystemPackage/GangClientService"
)
const HudClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/HudClientService"
)
const NavigationClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NavigationClientService"
)
const NoticeClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NoticeClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const RaidClientService = require("../SystemPackage/RaidClientService")
const RaidRules = require("../SystemPackage/RaidRules")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const UPDATE_SECONDS = 0.25
-- Beside the minimap, below a job's or a heist's box.
const BOX_SIZE, BOX_OFFSET = Vector2.new(262, 92), Vector2.new(146, 0)
const BELOW_TRACKER = 114
const TRACKERS = { "JobTracker", "HeistTracker" }
const CARRY_ATTRIBUTE = "RaidCrate"
const LOW_SECONDS = 30

local Module = {}

local me = Players.LocalPlayer

-- The raid, if the player's gang is in it.
local function getOwnRaid(): (RaidClientService.Raid?, boolean)
	local raid, gang = RaidClientService:GetRaid(), GangClientService:GetView().Gang
	if not raid or not gang then
		return nil, false
	end
	local isAttacker = raid.AttackerId == gang.Id
	return if isAttacker or raid.DefenderId == gang.Id then raid else nil, isAttacker
end

local function setWaypoint(name: string, position: Vector3)
	NavigationClientService:SetWaypoint({
		Name = name,
		Position = Vector2.new(position.X, position.Z),
	})
end

local function describe(raid: RaidClientService.Raid, isAttacker: boolean): string
	if raid.Phase == "Warning" then
		return if isAttacker
			then `Meet at {raid.HomeName}`
			else `Guard the crates at {raid.HomeName}`
	elseif me:GetAttribute(CARRY_ATTRIBUTE) then
		return "Carry the crate to the flag!"
	elseif isAttacker then
		return "Take crates to the flag"
	end
	return "Hit carriers, and bring crates back"
end

local function buildHudAsync()
	local cluster =
		HudClientService:CreateCluster("RaidTracker", Vector2.zero, BOX_SIZE, BOX_OFFSET)
	cluster.Visible = false
	NoticeClientService:KeepBelow(cluster)
	local box = Panel.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Panel.PanelColor,
		BackgroundTransparency = 0.1,
	}, cluster)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 8) }, box)
	Panel.create("UIStroke", { Color = Panel.DangerColor, Thickness = 1.5 }, box)
	local function addLabel(y: number, height: number, properties: { [string]: any }): TextLabel
		local label = Panel.createLabel(properties, box)
		label.Position = UDim2.fromOffset(10, y)
		label.Size = UDim2.new(1, -20, 0, height)
		label.TextXAlignment = Enum.TextXAlignment.Left
		return label
	end
	local title = addLabel(5, 20, { TextSize = 16, Font = Panel.BoldFont, TextWrapped = false })
	local status = addLabel(27, 18, { TextSize = 15, RichText = true })
	local goal = addLabel(47, 38, { TextSize = 15, TextYAlignment = Enum.TextYAlignment.Top })
	local playerGui = me:WaitForChild("PlayerGui")
	local phase = nil :: string?

	while true do
		task.wait(UPDATE_SECONDS)
		local raid, isAttacker = getOwnRaid()
		cluster.Visible = raid ~= nil
		if not raid then
			phase = nil
			continue
		end
		if raid.Phase ~= phase then
			phase = raid.Phase
			if phase == "Warning" then
				setWaypoint(raid.HomeName, raid.Home)
			end
		end
		local above = 0
		for _, name in TRACKERS do
			local tracker = playerGui:FindFirstChild(name)
			local other = tracker and tracker:FindFirstChild("Cluster")
			above += if other and (other :: GuiObject).Visible then 1 else 0
		end
		box.Position = UDim2.fromOffset(0, above * BELOW_TRACKER)
		local left = math.max(math.ceil(raid.EndsAt - workspace:GetServerTimeNow()), 0)
		local time = Panel.tint(
			string.format("⏱ %d:%02d", left // 60, left % 60),
			if left < LOW_SECONDS then Panel.DangerColor else Panel.TextColor
		)
		title.Text = if isAttacker
			then `🚨 Raid on {raid.DefenderName}`
			else `🚨 {raid.AttackerName} raids you`
		status.Text = if raid.Phase == "Warning"
			then `{time}   until it starts`
			else `{time}   📦 {raid.Taken}/{RaidRules.Crates} taken   {Panel.tint(
				formatMoney(raid.Taken * raid.CrateValue),
				Panel.MoneyColor
			)}`
		goal.Text = describe(raid, isAttacker)
	end
end

function Module:Init()
	task.spawn(buildHudAsync)
	me:GetAttributeChangedSignal(CARRY_ATTRIBUTE):Connect(function()
		local raid = getOwnRaid()
		if raid and me:GetAttribute(CARRY_ATTRIBUTE) then
			setWaypoint(raid.FlagName, raid.Flag)
		end
	end)
end

return Module

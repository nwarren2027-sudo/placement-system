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
const TerritoryCatalog = require("./TerritoryCatalog")
const TerritoryClientService = require("../SystemPackage/TerritoryClientService")

type Territory = TerritoryClientService.Territory

const UPDATE_SECONDS = 0.25
-- Beside the minimap, where a job's box also goes.
const BOX_SIZE, BOX_OFFSET = Vector2.new(262, 84), Vector2.new(146, 0)
const BELOW_TRACKER = 114
const TRACKERS = { "JobTracker", "HeistTracker" }
-- As on the reference sheet: ours, a rival's, and another gang's for those without one.
const RIVAL_COLOR = Color3.fromHex("E0484F")
const OTHER_COLOR = Color3.fromHex("8A4FD0")
const FREE_COLOR = Color3.fromHex("7C8790")

local Module = {}

local function getGangId(): string?
	local gang = GangClientService:GetView().Gang
	return gang and gang.Id
end

local function showOnMap()
	local areas = {} :: { NavigationClientService.Area }
	local own = getGangId()
	for _, territory in TerritoryClientService:GetAll() do
		local color = FREE_COLOR
		if territory.HolderId ~= "" then
			color = if territory.HolderId == own
				then Panel.AccentColor
				elseif own then RIVAL_COLOR
				else OTHER_COLOR
		end
		table.insert(areas, {
			Id = territory.Id,
			Center = territory.Center,
			Position = Vector2.new(territory.Position.X, territory.Position.Z),
			Color = color,
			Icon = if territory.Emblem ~= "" then territory.Emblem else "🚩",
		})
	end
	if #areas > 0 then
		NavigationClientService:SetAreas(TerritoryCatalog.District, areas)
	end
end

local function findTerritoryHere(): Territory?
	local character = Players.LocalPlayer.Character
	local position = character and character:GetPivot().Position
	for _, territory in TerritoryClientService:GetAll() do
		local offset = position and position - territory.Position
		if offset and Vector2.new(offset.X, offset.Z).Magnitude <= TerritoryCatalog.Radius then
			return territory
		end
	end
	return nil
end

-- What is going on at the flag, for this player.
local function describe(territory: Territory, own: string?): (string, Color3)
	local note = Players.LocalPlayer:GetAttribute("TerritoryNote")
	local isChallenger = territory.ChallengerId ~= "" and territory.ChallengerId == own
	local isHolder = territory.HolderId ~= "" and territory.HolderId == own
	local left = math.ceil(territory.LockedUntil - workspace:GetServerTimeNow())
	if left > 0 and not isHolder then
		return `Just taken. Opens in {math.ceil(left / 60)} min.`, Panel.MutedColor
	elseif typeof(note) == "string" and note ~= "" then
		return note, Panel.MoneyColor
	elseif territory.Status == "Blocked" then
		return "Another gang is here. Drive them off!", Panel.DangerColor
	elseif territory.Status == "Rising" and isChallenger then
		return "Taking it. Stay in the ring!", Panel.AccentColor
	elseif territory.Status == "Rising" then
		return `{territory.ChallengerName} is taking it!`, Panel.DangerColor
	elseif territory.Status == "Falling" and not isChallenger then
		return `Pushing {territory.ChallengerName} back`, Panel.AccentColor
	elseif isHolder then
		return "Your gang holds this.", Panel.AccentColor
	end
	return "Stand in the ring to take it.", Panel.TextColor
end

local function buildHudAsync()
	local cluster = HudClientService:CreateCluster("Territory", Vector2.zero, BOX_SIZE, BOX_OFFSET)
	local box = Panel.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Panel.PanelColor,
		BackgroundTransparency = 0.1,
		Visible = false,
	}, cluster)
	NoticeClientService:KeepBelow(box)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 8) }, box)
	Panel.create("UIStroke", { Color = Panel.BorderColor, Thickness = 1.5 }, box)
	local function addLabel(y: number, height: number, properties: { [string]: any }): TextLabel
		local label = Panel.createLabel(properties, box)
		label.Position = UDim2.fromOffset(10, y)
		label.Size = UDim2.new(1, -20, 0, height)
		label.TextXAlignment = Enum.TextXAlignment.Left
		return label
	end
	local title = addLabel(5, 20, { TextSize = 16, Font = Panel.BoldFont, TextWrapped = false })
	local status = addLabel(26, 34, { TextSize = 15, TextYAlignment = Enum.TextYAlignment.Top })
	local track = Panel.create("Frame", {
		Position = UDim2.new(0, 10, 1, -18),
		Size = UDim2.new(1, -20, 0, 9),
		BackgroundColor3 = Panel.BorderColor,
	}, box)
	Panel.create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, track)
	local fill = Panel.create("Frame", { BorderSizePixel = 0 }, track)
	Panel.create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, fill)
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	while true do
		task.wait(UPDATE_SECONDS)
		local territory = findTerritoryHere()
		box.Visible = territory ~= nil
		if not territory then
			continue
		end
		local hasTracker = false
		for _, name in TRACKERS do
			local tracker = playerGui:FindFirstChild(name)
			local other = tracker and tracker:FindFirstChild("Cluster")
			hasTracker = hasTracker or (other ~= nil and (other :: GuiObject).Visible)
		end
		box.Position = UDim2.fromOffset(0, if hasTracker then BELOW_TRACKER else 0)
		local own = getGangId()
		local isOurs = territory.ChallengerId == own
		local holder = if territory.HolderId == ""
			then "Free"
			else `{territory.Emblem} {territory.HolderName}`
		title.Text = `🚩 {territory.Name}  ·  {holder}`
		status.Text, status.TextColor3 = describe(territory, own)
		fill.Size = UDim2.fromScale(territory.Progress, 1)
		fill.BackgroundColor3 = if isOurs then Panel.AccentColor else Panel.DangerColor
	end
end

function Module:Init()
	task.spawn(buildHudAsync)
	TerritoryClientService:ObserveHolders(showOnMap)
	GangClientService:ObserveChanged(showOnMap)
end

return Module

--!strict

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")
const UserInputService = game:GetService("UserInputService")

const HudClientService = require("../SystemPackage/HudClientService")
const MapData = require("./MapData")
const MapMath = require("../SystemPackage/MapMath")
const MapView = require("../SystemPackage/MapView")
const NavigationClientService = require("../SystemPackage/NavigationClientService")
const NoticeClientService = require("../SystemPackage/NoticeClientService")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PhoneClientService = require("../SystemPackage/PhoneClientService")
const SettingsClientService = require(
	"@game/ServerScriptService/Modules/Systems/Core/SettingsSystem/SystemPackage/SettingsClientService"
)

const MINIMAP_SIZE = 134
const MINIMAP_SPAN = 700
const MINIMAP_SECONDS = 1 / 20
const PANEL_SIZE = Vector2.new(760, 364)
const MIN_SPAN, OPEN_SPAN, MAX_SPAN = 400, 2600, 9000
const ZOOM_STEP = 1.5
-- A press that moves less than this, in pixels, is a tap rather than a drag.
const TAP_DISTANCE = 8
const ARRIVE_DISTANCE = 30
const METERS_PER_STUD = 0.28
const ICONS = {
	ATM = "💳",
	Bank = "🏦",
	Business = "🏪",
	Food = "🍔",
	Dock = "⚓",
	Garage = "🅿",
	Home = "🏠",
	Jobs = "💼",
	Repair = "🔧",
	Service = "🏢",
	Shop = "🛍",
	Sight = "⭐",
} :: { [string]: string? }
-- Every kind shows up close. Only some are worth seeing from far away.
const KIND_SPANS = {
	ATM = 2000,
	Business = 2000,
	Dock = 9000,
	Garage = 2600,
	Repair = 2600,
	Food = 2600,
	Home = 5200,
	Jobs = 2600,
	Shop = 2600,
	Sight = 9000,
	Bank = 5200,
	Service = 9000,
} :: {
	[string]: number?,
}
const NAME_SPAN = 1300
const AREA_STEP, AREA_ICON_SPAN = 30, 5200
-- There are many of these, all alike, so the list shows the nearest one and the map no names.
const REPEATED_KINDS = {
	ATM = true,
	Business = true,
	Dock = true,
	Garage = true,
	Jobs = true,
	Repair = true,
} :: { [string]: boolean? }

local Module = {}

local data = MapData :: MapMath.MapData

-- The player's position and the way they and their camera face, clockwise from north.
local function getPlace(): (Vector2?, number, number)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = workspace.CurrentCamera
	if not root or not camera then
		return nil, 0, 0
	end
	local facing, look = root.CFrame.LookVector, camera.CFrame.LookVector
	return Vector2.new(root.Position.X, root.Position.Z),
		math.atan2(facing.X, -facing.Z),
		math.atan2(look.X, -look.Z)
end

local function formatDistance(studs: number): string
	local meters = studs * METERS_PER_STUD
	return if meters < 1000
		then `{math.round(meters)} m`
		else string.format("%.1f km", meters / 1000)
end

local function createIcon(text: string, size: number, zIndex: number): TextLabel
	return Panel.createLabel({
		Text = text,
		TextSize = size,
		TextWrapped = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size + 6, size + 6),
		TextStrokeTransparency = 0.3,
		ZIndex = zIndex,
	}, nil :: any)
end

local function addLabels(map: MapView.MapView)
	for _, place in data.Places do
		local position = Vector2.new(place.X, place.Z)
		local span = KIND_SPANS[place.Kind]
		-- Car service shares its spot with the gas station's store.
		local zIndex = if place.Kind == "Repair" then 3 else 2
		local icon = createIcon(ICONS[place.Kind] or "•", 16, zIndex)
		map:SetMarker(icon, position, { MaxSpan = span })
		if not REPEATED_KINDS[place.Kind] then
			local name = createIcon(place.Name, 13, 2)
			-- Hangs below its icon.
			name.AnchorPoint = Vector2.new(0.5, -0.5)
			map:SetMarker(name, position, { MaxSpan = NAME_SPAN, MinSpan = MINIMAP_SPAN })
		end
	end
	local areas = {} :: { { Name: string, Position: Vector2, Anchor: number } }
	for index, name in data.LandNames do
		local lowest, highest = Vector2.one * math.huge, Vector2.one * -math.huge
		local land = data.Land[index]
		for point = 2, #land, 2 do
			local position = Vector2.new(land[point], land[point + 1])
			lowest, highest = lowest:Min(position), highest:Max(position)
		end
		if name ~= "" then
			-- Names of neighboring islands go above and below by turns, or they would overlap.
			local anchor = if index % 2 == 0 then -0.2 else 1.2
			table.insert(areas, { Name = name, Position = (lowest + highest) / 2, Anchor = anchor })
		end
	end
	local named = {} :: { [string]: boolean? }
	for _, district in data.Districts do
		if not named[district.Name] then
			named[district.Name] = true
			local position = Vector2.new(district.X, district.Z)
			table.insert(areas, { Name = district.Name, Position = position, Anchor = 0.5 })
		end
	end
	for _, area in areas do
		local label = createIcon(area.Name, 15, 3)
		label.AnchorPoint = Vector2.new(0.5, area.Anchor)
		label.Font = Panel.BoldFont
		map:SetMarker(label, area.Position, { MinSpan = NAME_SPAN })
	end
end

-- Areas that other systems color, such as the neighborhoods that gangs hold.
local function showAreasAsync(map: MapView.MapView)
	while #select(2, NavigationClientService:GetAreas()) == 0 do
		task.wait(1)
	end
	local district, first = NavigationClientService:GetAreas()
	local centers = {}
	for _, area in first do
		centers[area.Id] = area.Center
	end
	local strips = MapMath.getStripsAsync(data, district, centers, AREA_STEP)
	local models, icons = {} :: { [string]: Model }, {} :: { [string]: TextLabel }
	for id in centers do
		models[id] = map:DrawArea(strips[id], AREA_STEP)
		icons[id] = createIcon("", 22, 4)
	end
	NavigationClientService:ObserveAreas(function()
		local _, areas = NavigationClientService:GetAreas()
		for _, area in areas do
			MapView.recolorArea(models[area.Id], area.Color)
			icons[area.Id].Text = area.Icon
			map:SetMarker(icons[area.Id], area.Position, { MaxSpan = AREA_ICON_SPAN })
		end
	end)
end

-- The waypoint's marker in the world itself, as seen on this screen.
local function showWaypointInWorld()
	local gui = Panel.create("ScreenGui", {
		Name = "WaypointMarker",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.None,
		DisplayOrder = -1,
	})
	local label = Panel.createLabel({
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(180, 60),
		TextColor3 = Panel.AccentColor,
		TextStrokeTransparency = 0,
		TextSize = 18,
		Font = Panel.BoldFont,
	}, gui)
	RunService.PreRender:Connect(function()
		local waypoint = NavigationClientService:GetWaypoint()
		local position = getPlace()
		local camera = workspace.CurrentCamera
		gui.Enabled = waypoint ~= nil and position ~= nil and camera ~= nil
		if not waypoint or not position or not camera then
			return
		end
		local distance = (waypoint.Position - position).Magnitude
		if distance < ARRIVE_DISTANCE then
			NavigationClientService:SetWaypoint(nil)
			if not waypoint.IsQuiet then
				NoticeClientService:Show(`You've arrived: {waypoint.Name}`)
			end
			return
		end
		-- The ground there may not have streamed in, so the marker stays at eye level.
		local target =
			Vector3.new(waypoint.Position.X, camera.CFrame.Position.Y, waypoint.Position.Y)
		local point = camera:WorldToViewportPoint(target)
		label.Visible = point.Z > 0
		label.Position = UDim2.fromOffset(point.X, point.Y)
		label.Text = `{waypoint.Name}\n{formatDistance(distance)}\n▼`
	end)
	task.spawn(function()
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	end)
end

local function buildAsync()
	local map = MapView.new(data)
	addLabels(map)
	task.spawn(showAreasAsync, map)
	local arrow = createIcon("▲", 28, 5)
	arrow.TextColor3 = Panel.AccentColor
	arrow.TextStrokeTransparency = 0
	local waypointIcon = createIcon("📍", 22, 4)
	NavigationClientService:ObserveChanged(function()
		local waypoint = NavigationClientService:GetWaypoint()
		if waypoint then
			map:SetMarker(waypointIcon, waypoint.Position, { IsAlwaysShown = true })
		else
			map:RemoveMarker(waypointIcon)
		end
	end)

	local minimap = HudClientService:CreateCluster(
		"Minimap",
		Vector2.zero,
		Vector2.new(MINIMAP_SIZE, MINIMAP_SIZE + 20)
	)
	local minimapButton = Panel.create("TextButton", {
		Name = "OpenMap",
		Text = "",
		Size = UDim2.fromOffset(MINIMAP_SIZE, MINIMAP_SIZE),
		BackgroundTransparency = 1,
	}, minimap)
	Panel.create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, minimapButton)
	Panel.create("UIStroke", {
		Color = Panel.PanelColor,
		Thickness = 4,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, minimapButton)
	-- Rides around the edge as the map turns.
	local northBadge = Panel.createLabel({
		Text = "N",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(18, 18),
		BackgroundTransparency = 0,
		BackgroundColor3 = Panel.PanelColor,
		TextSize = 14,
		Font = Panel.BoldFont,
		ZIndex = 6,
	}, minimapButton)
	Panel.create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, northBadge)
	local areaLabel = Panel.createLabel({
		Size = UDim2.fromOffset(MINIMAP_SIZE, 18),
		Position = UDim2.fromOffset(0, MINIMAP_SIZE + 3),
		TextSize = 13,
		TextStrokeTransparency = 0.3,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
	}, minimap)
	map.Frame.Parent = minimapButton
	map:SetRound(true)

	local panel = Panel.newAsync("Map", PANEL_SIZE)
	local root = panel.Root
	Panel.createLabel({
		Text = "Solmare Bay",
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.fromOffset(200, 44),
		TextSize = 20,
		Font = Panel.BoldFont,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
	local host = Panel.create("TextButton", {
		Name = "MapArea",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 58),
		Size = UDim2.fromOffset(500, PANEL_SIZE.Y - 70),
	}, root)
	local function addHeaderButton(text: string, x: number, width: number): TextButton
		local button = Panel.createButton(text, UDim2.fromOffset(width, 44), root)
		button.Position = UDim2.fromOffset(x, 8)
		button.BackgroundColor3 = Panel.TileColor
		return button
	end
	local findMeButton = addHeaderButton("Find me", 290, 110)
	local zoomOutButton = addHeaderButton("-", 408, 48)
	local zoomInButton = addHeaderButton("+", 464, 48)
	local clearButton = addHeaderButton("Clear marker", 524, 160)
	local list =
		Panel.createList(UDim2.fromOffset(524, 58), UDim2.fromOffset(224, PANEL_SIZE.Y - 70), root)
	Panel.create("UIListLayout", {
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, list)

	local center, span = Vector2.zero, OPEN_SPAN
	local function showFullMap()
		center = center:Max(Vector2.one * -4200):Min(Vector2.one * 4200)
		map:Show(center, span, 0)
	end
	local function zoom(factor: number)
		span = math.clamp(span * factor, MIN_SPAN, MAX_SPAN)
		showFullMap()
	end
	local function findMe()
		center = getPlace() or center
		showFullMap()
	end

	local function renderList()
		for _, child in list:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		local position = getPlace() or Vector2.zero
		local rows = {} :: { { Place: any, Distance: number } }
		local nearest = {} :: { [string]: { Place: any, Distance: number }? }
		for _, place in data.Places do
			local distance = (Vector2.new(place.X, place.Z) - position).Magnitude
			local row = { Place = place, Distance = distance }
			local best = nearest[place.Kind]
			if not REPEATED_KINDS[place.Kind] then
				table.insert(rows, row)
			elseif not best or distance < best.Distance then
				nearest[place.Kind] = row
			end
		end
		for _, row in nearest :: { [string]: any } do
			table.insert(rows, row)
		end
		table.sort(rows, function(first, second)
			return first.Distance < second.Distance
		end)
		for order, row in rows do
			local place = row.Place
			local button = Panel.createButton("", UDim2.new(1, -10, 0, 44), list)
			button.Name = place.Name
			button.LayoutOrder = order
			button.BackgroundColor3 = Panel.TileColor
			Panel.createLabel({
				Text = `{ICONS[place.Kind]} {place.Name}`,
				Size = UDim2.new(1, -72, 1, 0),
				Position = UDim2.fromOffset(8, 0),
				TextSize = 14,
				TextWrapped = false,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, button)
			Panel.createLabel({
				Text = formatDistance(row.Distance),
				Size = UDim2.new(0, 56, 1, 0),
				Position = UDim2.new(1, -62, 0, 0),
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Right,
			}, button)
			button.Activated:Connect(function()
				local target = Vector2.new(place.X, place.Z)
				NavigationClientService:SetWaypoint({ Name = place.Name, Position = target })
				center = target
				showFullMap()
			end)
		end
	end

	local function open()
		if panel:IsOpen() then
			panel:Close()
			return
		end
		map.Frame.Parent = host
		map:SetRound(false)
		span = OPEN_SPAN
		panel:Open(findMeButton)
		findMe()
		renderList()
	end
	panel.OnClosed = function()
		map.Frame.Parent = minimapButton
		map:SetRound(true)
	end
	HudClientService:AddButton({
		Name = "Map",
		Icon = "🗺",
		Order = 3,
		Key = Enum.KeyCode.M,
		GamepadKey = Enum.KeyCode.DPadRight,
		OnPressed = open,
	})
	PhoneClientService:AddApp({ Name = "Map", Icon = "🗺", Order = 1, OnPressed = open })
	minimapButton.Activated:Connect(open)
	findMeButton.Activated:Connect(findMe)
	zoomInButton.Activated:Connect(function()
		zoom(1 / ZOOM_STEP)
	end)
	zoomOutButton.Activated:Connect(function()
		zoom(ZOOM_STEP)
	end)
	clearButton.Activated:Connect(function()
		NavigationClientService:SetWaypoint(nil)
	end)

	local dragFrom, dragCenter = nil :: Vector2?, Vector2.zero
	local function getPoint(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y)
	end
	host.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragFrom, dragCenter = getPoint(input), center
		end
	end)
	host.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			zoom(ZOOM_STEP ^ -input.Position.Z)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local isPointer = input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		if dragFrom and isPointer and panel:IsOpen() then
			local moved = getPoint(input) - dragFrom
			if moved.Magnitude > TAP_DISTANCE then
				center = dragCenter - moved * (span / host.AbsoluteSize.Y)
				showFullMap()
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local isPointer = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		if not dragFrom or not isPointer then
			return
		end
		local wasTap = (getPoint(input) - dragFrom).Magnitude <= TAP_DISTANCE
		dragFrom = nil
		if wasTap and panel:IsOpen() then
			local point = (getPoint(input) - host.AbsolutePosition) / host.AbsoluteSize
			local position = MapMath.toWorld(map.View, point)
			local name = MapMath.getAreaName(data, position) or "Open water"
			NavigationClientService:SetWaypoint({ Name = name, Position = position })
		end
	end)

	while true do
		local position, facing, looking = getPlace()
		local isOpen = panel:IsOpen()
		minimap.Visible = not isOpen and SettingsClientService:Get("Minimap") == "On"
		if position then
			local isTurning = SettingsClientService:Get("MapTurns") == "On"
			local heading = if isTurning and not isOpen then looking else 0
			arrow.Rotation = math.deg(facing - heading)
			map:SetMarker(arrow, position)
			areaLabel.Text = MapMath.getAreaName(data, position) or "Solmare Bay"
			if minimap.Visible then
				map:Show(position, MINIMAP_SPAN, heading)
				northBadge.Position =
					UDim2.fromScale(0.5 - math.sin(heading) / 2, 0.5 - math.cos(heading) / 2)
			end
		end
		task.wait(MINIMAP_SECONDS)
	end
end

function Module:Init()
	showWaypointInWorld()
end

-- Reads settings, which exist once every Init has run.
function Module:Start()
	task.spawn(buildAsync)
end

return Module

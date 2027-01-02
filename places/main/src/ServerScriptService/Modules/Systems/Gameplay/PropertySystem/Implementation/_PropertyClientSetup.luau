--!strict

const Players = game:GetService("Players")
const TweenService = game:GetService("TweenService")

const CurrencyClientService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyClientService"
)
const HomeView = require("./HomeView")
const MapData = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/Implementation/MapData"
)
const NavigationClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NavigationClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PhoneClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/PhoneClientService"
)
const PropertyCatalog = require("./PropertyCatalog")
const PropertyClientService = require("../SystemPackage/PropertyClientService")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const PANEL_SIZE = Vector2.new(700, 364)
const APP_NAME = "Homes"
const TOP = 66
const HEIGHT = PANEL_SIZE.Y - TOP - 12
-- A second press buys or sells, so that one stray tap can't.
const CONFIRM_SECONDS = 4
-- By whether the button unlocks, and whether that is how the home is now.
const LOCK_TEXT = {
	[false] = { [false] = "🔒 Lock", [true] = "🔒 Locked" },
	[true] = { [false] = "🔓 Unlock", [true] = "🔓 Unlocked" },
}
const FADE = TweenInfo.new(0.25)

type Property = PropertyCatalog.Property

local Module = {}

local player = Players.LocalPlayer

local function showOnMap(property: Property)
	for _, place in MapData.Places do
		if place.Kind == "Home" and place.Name == property.Name then
			NavigationClientService:SetWaypoint({
				Name = property.Name,
				Position = Vector2.new(place.X, place.Z),
			})
		end
	end
end

-- Covers the screen while the player goes in or out.
local function addCurtain()
	local gui = Panel.create("ScreenGui", {
		Name = "HomeCurtain",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 50,
	})
	local cover = Panel.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Panel.PanelColor,
		BackgroundTransparency = 1,
	}, gui)
	gui.Parent = player:WaitForChild("PlayerGui")
	player:GetAttributeChangedSignal("IsMovingHome"):Connect(function()
		local isMoving = player:GetAttribute("IsMovingHome") == true
		local goal = { BackgroundTransparency = if isMoving then 0 else 1 }
		TweenService:Create(cover, FADE, goal):Play()
		local character, camera = player.Character, workspace.CurrentCamera
		if not isMoving and character and camera then
			-- Looking into the room, where the player faces.
			local frame = character:GetPivot()
			camera.CFrame = CFrame.lookAt(frame * Vector3.new(0, 4, 10), frame.Position)
		end
	end)
end

local function addButton(
	parent: Instance,
	text: string,
	order: number,
	color: Color3,
	onPressed: () -> ()
): TextButton
	local button = Panel.createButton(text, UDim2.new(1, -8, 0, 44), parent)
	button.Name = text
	button.LayoutOrder = order
	button.BackgroundColor3 = color
	button.Activated:Connect(onPressed)
	return button
end

local function addConfirmButton(
	parent: Instance,
	text: string,
	question: string,
	order: number,
	color: Color3,
	onConfirmed: () -> ()
): TextButton
	local confirmUntil = 0
	local button: TextButton
	button = addButton(parent, text, order, color, function()
		if os.clock() < confirmUntil then
			confirmUntil = 0
			button.Text = text
			onConfirmed()
			return
		end
		confirmUntil = os.clock() + CONFIRM_SECONDS
		button.Text = question
		task.delay(CONFIRM_SECONDS + 0.1, function()
			if os.clock() >= confirmUntil then
				button.Text = text
			end
		end)
	end)
	return button
end

local function addText(parent: Instance, text: string, order: number, color: Color3?): TextLabel
	return Panel.createLabel({
		Text = text,
		Size = UDim2.new(1, -8, 0, 30),
		LayoutOrder = order,
		TextSize = 18,
		TextColor3 = color or Panel.TextColor,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
end

local function addColumn(root: Instance, x: number, width: number, top: number?): ScrollingFrame
	local y = top or TOP
	local column = Panel.createList(
		UDim2.fromOffset(x, y),
		UDim2.fromOffset(width, PANEL_SIZE.Y - 12 - y),
		root
	)
	Panel.create("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, column)
	return column
end

-- Other players' homes at this address.
local function addHosts(column: Instance, visit: PropertyClientService.Visit, order: number)
	for index, host in visit.Hosts do
		addButton(
			column,
			if host.CanEnter then `Visit {host.Name}` else `🔒 {host.Name}`,
			order + index,
			if host.CanEnter then Panel.TileColor else Panel.OffColor,
			function()
				PropertyClientService:Request("Enter", visit.Id, host.UserId)
			end
		)
	end
end

local function fillForSale(page: Instance, property: Property, visit: PropertyClientService.Visit)
	local column = addColumn(page, 424, 264)
	local chip = Panel.createLabel({
		Text = formatMoney(property.Price),
		Size = UDim2.new(1, -8, 0, 42),
		BackgroundTransparency = 0,
		BackgroundColor3 = Panel.MoneyColor,
		TextColor3 = Color3.fromRGB(24, 20, 12),
		TextSize = 24,
		Font = Panel.BoldFont,
	}, column)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, chip)
	addConfirmButton(column, "Buy", "Press again to buy", 1, Panel.AccentColor, function()
		PropertyClientService:Request("Buy", visit.Id)
	end)
	for index, feature in property.Features do
		addText(column, `{feature.Icon}  {feature.Text}`, 1 + index)
	end
	addHosts(column, visit, 20)
end

local function fillKeys(column: Instance, propertyId: string, deed: PropertyClientService.Deed)
	local keys: { [string]: string } = deed.Keys or {}
	addText(column, "🔑  Who has a key", 0, Panel.MutedColor)
	local function addPerson(name: string, order: number, action: string?, onPressed: (() -> ())?)
		local card = Panel.createCard({
			Size = UDim2.new(1, -8, 0, 46),
			LayoutOrder = order,
		}, column)
		Panel.createLabel({
			Text = name,
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(1, -104, 1, 0),
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, card)
		if action and onPressed then
			local button = Panel.createButton(action, UDim2.fromOffset(82, 40), card)
			button.Name = `{order}{action}`
			button.AnchorPoint = Vector2.new(1, 0.5)
			button.Position = UDim2.new(1, -3, 0.5, 0)
			button.BackgroundColor3 = if action == "Remove"
				then Panel.DangerColor
				else Panel.AccentColor
			button.Activated:Connect(onPressed)
		end
	end
	addPerson("👑  You", 1)
	local order = 1
	for userId, name in keys do
		order += 1
		addPerson(name, order, "Remove", function()
			PropertyClientService:Request("TakeKey", propertyId, tonumber(userId))
		end)
	end
	local others = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and not keys[tostring(other.UserId)] then
			table.insert(others, other)
		end
	end
	addText(
		column,
		if #others > 0 then "Give a key to" else "Players who join show up here.",
		order + 1,
		Panel.MutedColor
	)
	for index, other in others do
		addPerson(other.DisplayName, order + 1 + index, "+ Add", function()
			PropertyClientService:Request("GiveKey", propertyId, other.UserId)
		end)
	end
end

local function buildAsync()
	local panel = Panel.newAsync("Home", PANEL_SIZE)
	local root = panel.Root
	local title = Panel.createLabel({
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.fromOffset(330, 44),
		TextSize = 20,
		Font = Panel.BoldFont,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
	local balanceLabel = Panel.createLabel({
		RichText = true,
		Position = UDim2.fromOffset(350, 8),
		Size = UDim2.fromOffset(280, 44),
		TextXAlignment = Enum.TextXAlignment.Right,
	}, root)
	local view = HomeView.create(UDim2.fromOffset(12, TOP), UDim2.fromOffset(400, HEIGHT), root)
	local sky = view.Parent :: Frame
	local page = Panel.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, root)

	local visit = nil :: PropertyClientService.Visit?
	local isAtDoor = false

	local function fillOwned(
		property: Property,
		deed: PropertyClientService.Deed,
		shown: PropertyClientService.Visit
	)
		local locks = addColumn(page, 12, 208, TOP + 176)
		for index, isOpen in { false, true } do
			local isNow = (deed.IsOpen == true) == isOpen
			addButton(
				locks,
				LOCK_TEXT[isOpen][isNow],
				index,
				if isNow then Panel.SelectedColor else Panel.TileColor,
				function()
					PropertyClientService:Request(if isOpen then "Unlock" else "Lock", shown.Id)
				end
			)
		end
		fillKeys(addColumn(page, 232, 256), shown.Id, deed)
		local actions = addColumn(page, 500, 188)
		if isAtDoor then
			addButton(actions, "Enter", 1, Panel.AccentColor, function()
				PropertyClientService:Request("Enter", shown.Id, player.UserId)
			end)
		else
			addButton(actions, "Show me", 1, Panel.AccentColor, function()
				showOnMap(property)
				panel:Close()
			end)
		end
		addText(actions, `📦  +{PropertyCatalog.Storage[property.Kind]} storage`, 2)
		if isAtDoor then
			local amount = formatMoney(math.round(property.Price * PropertyCatalog.SaleShare))
			addConfirmButton(
				actions,
				`Sell {amount}`,
				"Press again to sell",
				3,
				Panel.TileColor,
				function()
					PropertyClientService:Request("Sell", shown.Id)
				end
			)
			addHosts(actions, shown, 10)
		end
	end

	local function render()
		local property = visit and PropertyCatalog.Properties[visit.Id]
		if not visit or not property then
			return
		end
		local deed = PropertyClientService:GetOwned()[visit.Id]
		title.Text = `{property.Name}, {property.Area}`
		page:ClearAllChildren()
		sky.Size = if deed then UDim2.fromOffset(208, 166) else UDim2.fromOffset(400, HEIGHT)
		if deed then
			fillOwned(property, deed, visit)
		else
			fillForSale(page, property, visit)
		end
	end

	local function open(newVisit: PropertyClientService.Visit, isNear: boolean)
		visit, isAtDoor = newVisit, isNear
		HomeView.show(view, newVisit.Id)
		render()
		panel:Open(
			page:FindFirstChildWhichIsA("TextButton", true),
			if isNear then { Position = newVisit.Position, Distance = newVisit.Distance } else nil
		)
	end

	local function renderApp(list: ScrollingFrame)
		local owned = PropertyClientService:GetOwned()
		local order = 0
		local function add(id: string, property: Property, isOwned: boolean)
			order += 1
			local options = {
				{
					Text = "Show me",
					IsQuiet = isOwned,
					OnPressed = function()
						showOnMap(property)
					end,
				},
			} :: { Panel.Option }
			if isOwned then
				table.insert(options, {
					Text = "Manage",
					OnPressed = function()
						open({ Id = id, Position = Vector3.zero, Distance = 0, Hosts = {} }, false)
					end,
				})
			end
			Panel.createRow(
				list,
				order,
				if isOwned then `🔑 {property.Name}` else property.Name,
				if isOwned
					then `{property.Kind}, {property.Area}`
					else `{formatMoney(property.Price)}  {property.Kind}, {property.Area}`,
				options
			)
		end
		local ids = {}
		for id in PropertyCatalog.Properties do
			table.insert(ids, id)
		end
		local function getPrice(id: string): number
			return (PropertyCatalog.Properties[id] :: Property).Price
		end
		table.sort(ids, function(first, second)
			return getPrice(first) < getPrice(second)
		end)
		for _, isOwned in { true, false } do
			for _, id in ids do
				if (owned[id] ~= nil) == isOwned then
					add(id, PropertyCatalog.Properties[id] :: Property, isOwned)
				end
			end
		end
	end

	panel.OnClosed = function()
		HomeView.show(view, nil)
	end
	CurrencyClientService:ObserveChanged(function()
		local account = CurrencyClientService:GetAccount()
		balanceLabel.Text =
			`Cash {Panel.tint(formatMoney(account.Cash), Panel.MoneyColor)}   Bank {formatMoney(
				account.Bank
			)}`
	end)
	PropertyClientService:ObserveOpened(function(newVisit)
		open(newVisit, true)
	end)
	PropertyClientService:ObserveChanged(function()
		if panel:IsOpen() then
			render()
		end
		PhoneClientService:Refresh(APP_NAME)
	end)
	player:GetAttributeChangedSignal("IsMovingHome"):Connect(function()
		panel:Close()
	end)
	PhoneClientService:AddApp({ Name = APP_NAME, Icon = "🏠", Order = 3, Render = renderApp })
end

function Module:Init()
	task.spawn(addCurtain)
	task.spawn(buildAsync)
end

return Module

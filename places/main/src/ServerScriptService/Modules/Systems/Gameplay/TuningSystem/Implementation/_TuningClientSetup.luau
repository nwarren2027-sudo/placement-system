--!strict

const CarView = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/GarageSystem/Implementation/CarView"
)
const CurrencyClientService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyClientService"
)
const GarageClientService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/GarageSystem/SystemPackage/GarageClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const TuningCatalog = require("./TuningCatalog")
const TuningClientService = require("../SystemPackage/TuningClientService")
const VehicleCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/Implementation/VehicleCatalog"
)
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const PANEL_SIZE = Vector2.new(700, 364)
const LIST_WIDTH = 190
const DETAIL_X = LIST_WIDTH + 24
const DETAIL_WIDTH = PANEL_SIZE.X - DETAIL_X - 12
const PREVIEW_HEIGHT = 126
const OPTIONS_Y = 58 + PREVIEW_HEIGHT + 6
const OPTIONS_HEIGHT = PANEL_SIZE.Y - OPTIONS_Y - 64
const NOTES = {
	Repair = "Crashes and long drives wear a car down. Below 60% it gets slower.",
	Engine = "Faster, and quicker off the line.",
	Brakes = "Stops in less distance.",
	Tires = "Holds the road better in turns.",
} :: { [string]: string? }

local Module = {}

local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function buildAsync()
	local panel = Panel.newAsync("Tuning", PANEL_SIZE)
	local root = panel.Root
	local title = Panel.createLabel({
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.fromOffset(LIST_WIDTH, 44),
		TextSize = 20,
		Text = "Car service",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
	title.Name = "Title"
	local balanceLabel = Panel.createLabel({
		Position = UDim2.fromOffset(DETAIL_X, 8),
		Size = UDim2.fromOffset(DETAIL_WIDTH - 60, 44),
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
	local list = Panel.createList(
		UDim2.fromOffset(12, 58),
		UDim2.fromOffset(LIST_WIDTH, PANEL_SIZE.Y - 70),
		root
	)
	Panel.create("UIListLayout", {
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, list)
	local preview = CarView.create(
		UDim2.fromOffset(DETAIL_X, 58),
		UDim2.fromOffset(DETAIL_WIDTH, PREVIEW_HEIGHT),
		root
	)
	local nameLabel = Panel.createLabel({
		Position = UDim2.fromOffset(DETAIL_X + 10, 60),
		Size = UDim2.fromOffset(DETAIL_WIDTH - 20, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
	local grid = Panel.createList(
		UDim2.fromOffset(DETAIL_X, OPTIONS_Y),
		UDim2.fromOffset(DETAIL_WIDTH, OPTIONS_HEIGHT),
		root
	)
	Panel.create("UIGridLayout", {
		CellPadding = UDim2.fromOffset(6, 6),
		CellSize = UDim2.fromOffset(110, 46),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	-- Room for the outline of the chosen option.
	Panel.create("UIPadding", {
		PaddingLeft = UDim.new(0, 2),
		PaddingTop = UDim.new(0, 2),
	}, grid)
	local note = Panel.createLabel({
		Position = UDim2.fromOffset(DETAIL_X, OPTIONS_Y),
		Size = UDim2.fromOffset(DETAIL_WIDTH, OPTIONS_HEIGHT),
		TextSize = 17,
	}, root)
	note.Name = "Note"
	local buyButton = Panel.createButton("", UDim2.fromOffset(DETAIL_WIDTH, 48), root)
	buyButton.Name = "Buy"
	buyButton.Position = UDim2.fromOffset(DETAIL_X, PANEL_SIZE.Y - 58)

	local kindButtons = {} :: { [string]: TextButton }
	local shownKind = TuningCatalog.Kinds[1]
	local shownOption = nil :: string?

	local function getCar(): { Model: string, [string]: any }?
		local state = GarageClientService:GetState()
		return if state.OutId then state.Owned[state.OutId] else nil
	end

	-- Shows the chosen option on the car and what it costs.
	local function showOption()
		local car = getCar()
		if not car then
			return
		end
		for _, button in grid:GetChildren() do
			if button:IsA("TextButton") then
				local stroke = button:FindFirstChildOfClass("UIStroke") :: UIStroke
				stroke.Enabled = button.Name == shownOption
			end
		end
		local offer = TuningCatalog.getOffer(car, shownKind.Id, shownOption or "")
		local changed = table.clone(car)
		if offer then
			changed[offer.Key] = offer.Value
		end
		CarView.show(preview, car.Model, TuningCatalog.getLook(changed))
		buyButton.Active = offer ~= nil
		buyButton.AutoButtonColor = offer ~= nil
		buyButton.BackgroundColor3 = if offer then Panel.AccentColor else Panel.OffColor
		if offer then
			buyButton.Text = `{offer.Name}: {formatMoney(offer.Price)}`
		elseif shownKind.Id == "Repair" then
			buyButton.Text = "Nothing to repair"
		elseif shownKind.Levels then
			buyButton.Text = "Fully upgraded"
		elseif shownKind.Id == "Paint" and not TuningCatalog.canPaint(car.Model) then
			buyButton.Text = "This car can't be painted"
		else
			buyButton.Text = "On your car now"
		end
	end

	local function showKind()
		local car = getCar()
		if not car then
			panel:Close()
			return
		end
		for id, button in kindButtons do
			button.BackgroundColor3 = if id == shownKind.Id
				then Panel.AccentColor
				else Panel.TileColor
		end
		local condition = math.ceil(car.Condition or 100)
		nameLabel.Text = `{VehicleCatalog.Vehicles[car.Model].Name}, condition {condition}%`
		clear(grid)
		local options = shownKind.Options
		local isPaintless = shownKind.Id == "Paint" and not TuningCatalog.canPaint(car.Model)
		grid.Visible = options ~= nil and not isPaintless
		note.Visible = not grid.Visible
		if options and not isPaintless then
			shownOption = car[shownKind.Id] or options[1].Id
			for index, option in options do
				local button = Panel.createButton(option.Name, UDim2.new(), grid)
				button.Name = option.Id
				button.LayoutOrder = index
				button.TextSize = 14
				button.BackgroundColor3 = Panel.TileColor
				Panel.create("UIStroke", {
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					Color = Color3.new(1, 1, 1),
					Enabled = false,
					Thickness = 2,
				}, button)
				Panel.create("UIPadding", { PaddingRight = UDim.new(0, 4) }, button)
				if option.Color then
					button.TextXAlignment = Enum.TextXAlignment.Left;
					(button:FindFirstChildOfClass("UIPadding") :: UIPadding).PaddingLeft =
						UDim.new(0, 36)
					local swatch = Panel.create("Frame", {
						AnchorPoint = Vector2.new(0, 0.5),
						Position = UDim2.new(0, -28, 0.5, 0),
						Size = UDim2.fromOffset(22, 22),
						BackgroundColor3 = option.Color,
					}, button)
					Panel.create("UICorner", {}, swatch)
				end
				button.Activated:Connect(function()
					shownOption = option.Id
					showOption()
				end)
			end
		else
			local levels = shownKind.Levels
			local level = car[shownKind.Id] or 0
			shownOption = if levels then tostring(level + 1) else nil
			note.Text = if isPaintless
				then "This body only comes in one color. Wheels and glow still fit it."
				else NOTES[shownKind.Id] or ""
			if levels then
				note.Text ..= `\nLevel {level} of {levels}`
			elseif not isPaintless then
				note.Text ..= `\nCondition {condition}%`
			end
		end
		showOption()
	end

	for index, kind in TuningCatalog.Kinds do
		local button = Panel.createButton(kind.Name, UDim2.new(1, -10, 0, 44), list)
		button.Name = kind.Id
		button.LayoutOrder = index
		button.Activated:Connect(function()
			shownKind = kind
			showKind()
		end)
		kindButtons[kind.Id] = button
	end
	buyButton.Activated:Connect(function()
		if buyButton.Active then
			TuningClientService:Request(shownKind.Id, shownOption or "")
		end
	end)
	CurrencyClientService:ObserveChanged(function()
		local account = CurrencyClientService:GetAccount()
		balanceLabel.Text = `Cash {formatMoney(account.Cash)}      Bank {formatMoney(account.Bank)}`
	end)
	GarageClientService:ObserveChanged(function()
		if panel:IsOpen() then
			showKind()
		end
	end)
	TuningClientService:ObserveOpened(function(position, distance)
		panel:Open(kindButtons[shownKind.Id], { Position = position, Distance = distance })
		showKind()
	end)
end

function Module:Init()
	task.spawn(buildAsync)
end

return Module

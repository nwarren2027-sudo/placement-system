--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const CurrencyClientService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyClientService"
)
const GarageClientService = require("../SystemPackage/GarageClientService")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const VehicleCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/Implementation/VehicleCatalog"
)
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const PANEL_SIZE = Vector2.new(700, 364)
const LIST_WIDTH = 250
const DETAIL_X = LIST_WIDTH + 24
const DETAIL_WIDTH = PANEL_SIZE.X - DETAIL_X - 12
const PREVIEW_HEIGHT = 158
-- A second press buys, so that one stray tap can't spend a fortune.
const CONFIRM_SECONDS = 4
const VIEW_DIRECTION = Vector3.new(-0.75, 0.35, -1).Unit
-- Each bar is full at this value, a little above the fastest car's.
const STATS = {
	{ Name = "Top speed", Key = "TopSpeed", Full = 180 },
	{ Name = "Acceleration", Key = "Acceleration", Full = 66 },
	{ Name = "Grip", Key = "Grip", Full = 1.15 },
}

local Module = {}

local function showPicture(view: ViewportFrame, modelId: string)
	view:ClearAllChildren()
	local previews = ReplicatedStorage:FindFirstChild("VehiclePreviews")
	local source = previews and previews:FindFirstChild(modelId)
	if not source then
		return
	end
	local model = source:Clone() :: Model
	model:PivotTo(CFrame.identity)
	model.Parent = view
	local camera = Instance.new("Camera")
	camera.FieldOfView = 24
	local middle = Vector3.yAxis * 2.6
	camera.CFrame = CFrame.lookAt(middle + VIEW_DIRECTION * 30, middle)
	camera.Parent = view
	view.CurrentCamera = camera
end

local function createDetail(root: Instance): (modelId: string, price: number) -> ()
	local preview = Panel.create("ViewportFrame", {
		Position = UDim2.fromOffset(DETAIL_X, 58),
		Size = UDim2.fromOffset(DETAIL_WIDTH, PREVIEW_HEIGHT),
		BackgroundColor3 = Panel.TileColor,
		Ambient = Color3.fromRGB(170, 170, 170),
		LightDirection = Vector3.new(0.6, -1, 0.8),
	}, root)
	Panel.create("UICorner", {}, preview)
	local nameLabel = Panel.createLabel({
		Position = UDim2.fromOffset(DETAIL_X + 10, 62),
		Size = UDim2.fromOffset(DETAIL_WIDTH - 20, 24),
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
	local bars = {}
	for index, stat in STATS do
		local y = 58 + PREVIEW_HEIGHT + 6 + (index - 1) * 24
		Panel.createLabel({
			Text = stat.Name,
			Position = UDim2.fromOffset(DETAIL_X, y),
			Size = UDim2.fromOffset(110, 22),
			TextXAlignment = Enum.TextXAlignment.Left,
		}, root)
		local track = Panel.create("Frame", {
			Position = UDim2.fromOffset(DETAIL_X + 114, y + 6),
			Size = UDim2.fromOffset(DETAIL_WIDTH - 114, 10),
			BackgroundColor3 = Panel.TileColor,
		}, root)
		Panel.create("UICorner", {}, track)
		bars[index] = Panel.create("Frame", { BackgroundColor3 = Panel.AccentColor }, track)
		Panel.create("UICorner", {}, bars[index])
	end

	local buyButton = Panel.createButton("", UDim2.fromOffset(DETAIL_WIDTH, 48), root)
	buyButton.Name = "Buy"
	buyButton.Position = UDim2.fromOffset(DETAIL_X, PANEL_SIZE.Y - 58)
	local shownId, shownPrice = "", 0
	local confirmUntil = 0
	local function renderButton()
		buyButton.Text = if os.clock() < confirmUntil
			then `Press again to pay {formatMoney(shownPrice)}`
			else `Buy {formatMoney(shownPrice)}`
	end
	buyButton.Activated:Connect(function()
		if os.clock() < confirmUntil then
			confirmUntil = 0
			GarageClientService:Request("Buy", shownId)
		else
			confirmUntil = os.clock() + CONFIRM_SECONDS
			task.delay(CONFIRM_SECONDS + 0.1, renderButton)
		end
		renderButton()
	end)

	return function(modelId, price)
		local vehicle = VehicleCatalog.Vehicles[modelId]
		shownId, shownPrice, confirmUntil = modelId, price, 0
		renderButton()
		nameLabel.Text = `{vehicle.Name}, {#vehicle.Seats} seats`
		showPicture(preview, modelId)
		for index, stat in STATS do
			bars[index].Size = UDim2.fromScale(vehicle.Handling[stat.Key] / stat.Full, 1)
		end
	end
end

local function buildAsync()
	local panel = Panel.newAsync("Dealer", PANEL_SIZE)
	local root = panel.Root
	local title = Panel.createLabel({
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.fromOffset(LIST_WIDTH, 44),
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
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
	local showDetail = createDetail(root)

	CurrencyClientService:ObserveChanged(function()
		local account = CurrencyClientService:GetAccount()
		balanceLabel.Text = `Cash {formatMoney(account.Cash)}      Bank {formatMoney(account.Bank)}`
	end)
	GarageClientService:SetOpener("Dealer", function(visit)
		title.Text = visit.Name
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local buttons = {} :: { [string]: TextButton }
		local function choose(modelId: string)
			for id, button in buttons do
				button.BackgroundColor3 = if id == modelId
					then Panel.AccentColor
					else Panel.TileColor
			end
			showDetail(modelId, visit.Prices[modelId])
		end
		local cheapest = nil :: string?
		for modelId, price in visit.Prices do
			local button = Panel.createButton("", UDim2.new(1, -10, 0, 44), list)
			button.Name = modelId
			-- Cheapest first.
			button.LayoutOrder = price
			for _, side in { "Left", "Right" } do
				Panel.createLabel({
					Text = if side == "Left"
						then VehicleCatalog.Vehicles[modelId].Name
						else formatMoney(price),
					Position = UDim2.fromOffset(10, 0),
					Size = UDim2.new(1, -20, 1, 0),
					TextXAlignment = (Enum.TextXAlignment :: any)[side],
				}, button)
			end
			button.Activated:Connect(function()
				choose(modelId)
			end)
			buttons[modelId] = button
			if not cheapest or price < visit.Prices[cheapest] then
				cheapest = modelId
			end
		end
		if cheapest then
			choose(cheapest)
			panel:Open(buttons[cheapest], { Position = visit.Position, Distance = visit.Distance })
		end
	end)
end

function Module:Init()
	task.spawn(buildAsync)
end

return Module

--!strict

const ContextActionService = game:GetService("ContextActionService")
const Players = game:GetService("Players")

const GarageClientService = require("../SystemPackage/GarageClientService")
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
const VehicleCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/Implementation/VehicleCatalog"
)

const PANEL_SIZE = Vector2.new(520, 364)
const LOCK_ACTION = "ToggleCarLock"
const APP_NAME = "Cars"
const BUTTON_WIDTH = 110

type Option = { Text: string, OnPressed: () -> () }

local Module = {}

local function addRow(
	parent: Instance,
	order: number,
	title: string,
	detail: string,
	options: { Option }
)
	local row = Panel.create("Frame", {
		Size = UDim2.new(1, -10, 0, 58),
		LayoutOrder = order,
		BackgroundColor3 = Panel.TileColor,
	}, parent)
	Panel.create("UICorner", {}, row)
	local textWidth = -24 - #options * (BUTTON_WIDTH + 6)
	for index, text in { title, detail } do
		Panel.createLabel({
			Text = text,
			Position = UDim2.fromOffset(12, if index == 1 then 8 else 30),
			Size = UDim2.new(1, textWidth, 0, 20),
			TextSize = if index == 1 then 17 else 13,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)
	end
	for index, option in options do
		local button = Panel.createButton(option.Text, UDim2.fromOffset(BUTTON_WIDTH, 44), row)
		-- Names say which button a controller was on when the page is drawn again.
		button.Name = `{order}{option.Text}`
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -7 - (#options - index) * (BUTTON_WIDTH + 6), 0.5, 0)
		button.Activated:Connect(option.OnPressed)
	end
end

-- Draws a row for each car the player owns, by name.
local function addCars(parent: Instance, getOptions: (carId: string, isOut: boolean) -> { Option })
	local state = GarageClientService:GetState()
	local cars = {}
	for carId, car in state.Owned do
		local vehicle = VehicleCatalog.Vehicles[car.Model]
		if vehicle then
			table.insert(cars, { Id = carId, Name = vehicle.Name })
		end
	end
	table.sort(cars, function(first, second)
		return if first.Name == second.Name then first.Id < second.Id else first.Name < second.Name
	end)
	for order, car in cars do
		local isOut = car.Id == state.OutId
		local detail = if not isOut
			then "In the garage"
			elseif state.IsLocked then "Out, locked"
			else "Out, unlocked"
		addRow(parent, order, car.Name, detail, getOptions(car.Id, isOut))
	end
	if #cars == 0 then
		Panel.createLabel({
			Text = "You don't own a car yet. Bayline Motors sells them: find it on your map.",
			Size = UDim2.new(1, -10, 0, 60),
			TextSize = 16,
		}, parent)
	end
end

local function findNearestGarage(): Vector2?
	local character = Players.LocalPlayer.Character
	local position = character and character:GetPivot().Position or Vector3.zero
	local best, bestDistance = nil :: Vector2?, math.huge
	for _, place in MapData.Places do
		local spot = Vector2.new(place.X, place.Z)
		local distance = (spot - Vector2.new(position.X, position.Z)).Magnitude
		if place.Kind == "Garage" and distance < bestDistance then
			best, bestDistance = spot, distance
		end
	end
	return best
end

local function renderApp(page: ScrollingFrame)
	addRow(page, 0, "Nearest garage", "Bring out or put away your cars there", {
		{
			Text = "Show me",
			OnPressed = function()
				local position = findNearestGarage()
				if position then
					NavigationClientService:SetWaypoint({ Name = "Garage", Position = position })
				end
			end,
		},
	})
	addCars(page, function(_, isOut)
		if not isOut then
			return {}
		end
		local isLocked = GarageClientService:GetState().IsLocked
		return {
			{
				Text = "Find it",
				OnPressed = function()
					GarageClientService:Request("Locate")
				end,
			},
			{
				Text = if isLocked then "Unlock" else "Lock",
				OnPressed = function()
					GarageClientService:Request("ToggleLock")
				end,
			},
		}
	end)
end

local function buildGarageAsync()
	local panel = Panel.newAsync("Garage", PANEL_SIZE)
	Panel.createLabel({
		Text = "Your cars",
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.new(1, -80, 0, 44),
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, panel.Root)
	local list = Panel.createList(UDim2.fromOffset(12, 58), UDim2.new(1, -24, 1, -94), panel.Root)
	Panel.createLabel({
		Text = "Lock or unlock with L, left on the D-pad, or the Cars app on your phone.",
		Position = UDim2.new(0, 12, 1, -32),
		Size = UDim2.new(1, -24, 0, 24),
		TextSize = 13,
	}, panel.Root)

	local function render()
		list:ClearAllChildren()
		Panel.create("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, list)
		addCars(list, function(carId, isOut)
			local options = {
				{
					Text = if isOut then "Bring here" else "Bring out",
					OnPressed = function()
						GarageClientService:Request("Retrieve", carId)
					end,
				},
			}
			if isOut then
				table.insert(options, {
					Text = "Put away",
					OnPressed = function()
						GarageClientService:Request("Store")
					end,
				})
			end
			return options
		end)
	end
	GarageClientService:ObserveChanged(function()
		if panel:IsOpen() then
			render()
		end
	end)
	GarageClientService:SetOpener("Garage", function(visit)
		render()
		panel:Open(
			list:FindFirstChildWhichIsA("TextButton", true),
			{ Position = visit.Position, Distance = visit.Distance }
		)
	end)
end

function Module:Init()
	PhoneClientService:AddApp({ Name = APP_NAME, Icon = "🚗", Order = 3, Render = renderApp })
	GarageClientService:ObserveChanged(function()
		PhoneClientService:Refresh(APP_NAME)
	end)
	GarageClientService:ObserveLocated(function(position)
		NavigationClientService:SetWaypoint({
			Name = "Your car",
			Position = Vector2.new(position.X, position.Z),
		})
	end)
	ContextActionService:BindAction(LOCK_ACTION, function(_, state, input)
		-- While a screen is open, the D-pad moves between its buttons.
		local isTaken = Panel.isAnyOpen() and input.KeyCode == Enum.KeyCode.DPadLeft
		if isTaken or not GarageClientService:GetState().OutId then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			GarageClientService:Request("ToggleLock")
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.L, Enum.KeyCode.DPadLeft)
	task.spawn(buildGarageAsync)
end

return Module

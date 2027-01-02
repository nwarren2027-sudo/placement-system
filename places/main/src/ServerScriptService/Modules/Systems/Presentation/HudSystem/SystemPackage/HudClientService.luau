--!strict

--[[
	The parts of the screen that are always there: a row of buttons that any system
	can add to, and clusters that sit in a corner and fit the screen's size.
]]

const ContextActionService = game:GetService("ContextActionService")
const Players = game:GetService("Players")
const UserInputService = game:GetService("UserInputService")

const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

-- The screen height, in pixels, that clusters are laid out for.
const DESIGN_HEIGHT = 420
const MIN_SCALE, MAX_SCALE = 0.9, 1.5
const BUTTON_SIZE = 56
-- The minimap column has to end above Roblox's jump button and the ones around it.
const COLUMN_HEIGHT, TOUCH_CONTROLS_HEIGHT = 226, 140

export type Button = {
	Name: string,
	Icon: string,
	Order: number,
	Key: Enum.KeyCode,
	GamepadKey: Enum.KeyCode,
	OnPressed: () -> (),
}

local Module = {}

local sizeFactor = 1
local fitters = {} :: { () -> () }
local buttonRail = nil :: Frame?

-- Makes every cluster larger or smaller than its usual size.
function Module:SetSize(factor: number)
	sizeFactor = factor
	for _, fit in fitters do
		fit()
	end
end

--[[
	Makes an empty frame against an edge or corner, such as Vector2.new(1, 0) for the
	top right. Each has its own ScreenGui, so a change in one redraws nothing else.
	touch is where it goes instead on a touchscreen, whose lower corners are for thumbs.
]]
function Module:CreateCluster(
	name: string,
	corner: Vector2,
	size: Vector2,
	offset: Vector2?,
	touch: { Corner: Vector2, Offset: Vector2 }?
): Frame
	local gui = Panel.create("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
	})
	local frame = Panel.create("Frame", {
		Name = "Cluster",
		AnchorPoint = corner,
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundTransparency = 1,
	}, gui)
	local scale = Panel.create("UIScale", {}, frame)
	local function fit()
		local fitted = math.clamp(gui.AbsoluteSize.Y / DESIGN_HEIGHT, MIN_SCALE, MAX_SCALE)
		local wanted = fitted * sizeFactor
		local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		if isTouch then
			local room = gui.AbsoluteSize.Y - TOUCH_CONTROLS_HEIGHT
			wanted = math.min(wanted, math.max(room / COLUMN_HEIGHT, 0.8))
		end
		scale.Scale = wanted
		local place = if touch and isTouch
			then touch
			else { Corner = corner, Offset = offset or Vector2.zero }
		local inset = (Vector2.new(0.5, 0.5) - place.Corner) * 16
		local moved = place.Offset * scale.Scale + inset
		frame.AnchorPoint = place.Corner
		frame.Position = UDim2.new(place.Corner.X, moved.X, place.Corner.Y, moved.Y)
	end
	table.insert(fitters, fit)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)
	task.spawn(function()
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		fit()
	end)
	return frame
end

-- Made by whichever button comes first, so that it doesn't matter which module loads first.
local function getButtonRail(): Frame
	if not buttonRail then
		local size = Vector2.new(184, BUTTON_SIZE)
		local rail = Module:CreateCluster("HudButtons", Vector2.new(1, 0), size, Vector2.new(0, 72))
		Panel.create("UIListLayout", {
			Padding = UDim.new(0, 8),
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, rail)
		buttonRail = rail
		return rail
	end
	return buttonRail
end

-- Adds a button to the row under the player's money, and its keys.
function Module:AddButton(options: Button)
	local size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE)
	local button = Panel.createButton("", size, getButtonRail())
	button.Name = options.Name
	button.LayoutOrder = options.Order
	button.BackgroundColor3 = Panel.PanelColor
	button.BackgroundTransparency = 0.12
	Panel.createLabel({
		Text = options.Icon,
		TextSize = 24,
		Size = UDim2.new(1, 0, 0, 34),
		Position = UDim2.fromOffset(0, 2),
	}, button)
	local label = Panel.createLabel({
		TextSize = 13,
		TextWrapped = false,
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.new(0, 0, 1, -20),
	}, button)
	local function showKey()
		local isKeyboard = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		label.Text = if isKeyboard then `{options.Name} [{options.Key.Name}]` else options.Name
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(showKey)
	showKey()

	button.Activated:Connect(options.OnPressed)
	ContextActionService:BindAction(`Hud{options.Name}`, function(_, state, input)
		-- While a screen is open, the D-pad moves between its buttons.
		if Panel.isAnyOpen() and input.KeyCode == options.GamepadKey then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			options.OnPressed()
		end
		return Enum.ContextActionResult.Sink
	end, false, options.Key, options.GamepadKey)
end

return Module

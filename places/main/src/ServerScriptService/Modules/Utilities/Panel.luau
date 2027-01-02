--!strict

--[[
	The window every game screen opens in, and the parts they are made of. Only one is
	open at a time. Client only.
]]

const ContextActionService = game:GetService("ContextActionService")
const GuiService = game:GetService("GuiService")
const Players = game:GetService("Players")
const UserInputService = game:GetService("UserInputService")

const CLOSE_ACTION = "ClosePanel"
const WATCH_SECONDS = 0.3
const WHITE = Color3.new(1, 1, 1)

const Module = {}

Module.PanelColor = Color3.fromRGB(20, 24, 32)
Module.TileColor = Color3.fromRGB(42, 49, 64)
Module.AccentColor = Color3.fromRGB(38, 110, 190)
Module.OffColor = Color3.fromRGB(34, 38, 48)

const Panel = {}
Panel.__index = Panel
export type Panel = typeof(setmetatable(
	{} :: {
		Gui: ScreenGui,
		Root: TextButton,
		CloseButton: TextButton,
		-- Runs after the panel closes, however that happened.
		OnClosed: (() -> ())?,
		_Near: { Position: Vector3, Distance: number }?,
	},
	Panel
))

local openPanel = nil :: Panel?

function Module.create(className: string, properties: { [string]: any }, parent: Instance?): any
	local instance = Instance.new(className) :: any
	for name, value in properties do
		instance[name] = value
	end
	instance.Parent = parent
	return instance
end

function Module.createButton(text: string, size: UDim2, parent: Instance): TextButton
	local button = Module.create("TextButton", {
		Text = text,
		Size = size,
		BackgroundColor3 = Module.AccentColor,
		TextColor3 = WHITE,
		TextSize = 17,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Enum.Font.GothamMedium,
	}, parent)
	Module.create("UICorner", {}, button)
	return button
end

function Module.createLabel(properties: { [string]: any }, parent: Instance): TextLabel
	local label = Module.create("TextLabel", {
		BackgroundTransparency = 1,
		TextColor3 = WHITE,
		TextSize = 15,
		TextWrapped = true,
		Font = Enum.Font.GothamMedium,
	}, parent)
	for name, value in properties do
		label[name] = value
	end
	return label
end

function Module.createList(position: UDim2, size: UDim2, parent: Instance): ScrollingFrame
	return Module.create("ScrollingFrame", {
		Position = position,
		Size = size,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Selectable = false,
	}, parent)
end

--[[
	Makes a closed panel of this size, in the units its contents are laid out in. It
	grows or shrinks to fit the screen.
]]
function Module.newAsync(name: string, size: Vector2): Panel
	local gui = Module.create("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 5,
	})
	-- A modal button also frees the mouse in first person and stops clicks reaching the world.
	local root = Module.create("TextButton", {
		Name = "Panel",
		Text = "",
		AutoButtonColor = false,
		Modal = true,
		Selectable = false,
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundColor3 = Module.PanelColor,
		BackgroundTransparency = 0.08,
	}, gui)
	Module.create("UICorner", {}, root)
	local closeButton = Module.createButton("X", UDim2.fromOffset(44, 44), root)
	closeButton.Name = "Close"
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.new(1, -12, 0, 8)
	closeButton.BackgroundColor3 = Module.TileColor

	local scale = Module.create("UIScale", {}, root)
	local function fitScreen()
		local room = gui.AbsoluteSize - Vector2.new(24, 16)
		scale.Scale = math.clamp(math.min(room.X / size.X, room.Y / size.Y), 0.5, 1.5)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	fitScreen()

	local self: Panel =
		setmetatable({ Gui = gui, Root = root, CloseButton = closeButton }, Panel) :: any
	closeButton.Activated:Connect(function()
		self:Close()
	end)
	return self
end

function Module.isAnyOpen(): boolean
	return openPanel ~= nil
end

function Panel.IsOpen(self: Panel): boolean
	return openPanel == self
end

local function closeWhenFarAsync(self: Panel)
	local near = self._Near
	while near and self._Near == near and self:IsOpen() do
		local character = Players.LocalPlayer.Character
		local position = character and character:GetPivot().Position
		if position and (position - near.Position).Magnitude > near.Distance then
			self:Close()
		end
		task.wait(WATCH_SECONDS)
	end
end

--[[
	Opens the panel and closes any other. firstFocus is what a controller selects
	first. With near, the panel closes once the player walks out of that range.
]]
function Panel.Open(
	self: Panel,
	firstFocus: GuiObject?,
	near: { Position: Vector3, Distance: number }?
)
	if openPanel and openPanel ~= self then
		openPanel:Close()
	end
	openPanel = self
	self._Near = near
	self.Root.Visible = true
	-- Above crouching, which also uses this button.
	ContextActionService:BindActionAtPriority(CLOSE_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			self:Close()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = firstFocus or self.CloseButton
	end
	if near then
		task.spawn(closeWhenFarAsync, self)
	end
end

function Panel.Close(self: Panel)
	if openPanel ~= self then
		return
	end
	openPanel = nil
	self._Near = nil
	self.Root.Visible = false
	ContextActionService:UnbindAction(CLOSE_ACTION)
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(self.Gui) then
		GuiService.SelectedObject = nil
	end
	if self.OnClosed then
		self.OnClosed()
	end
end

return Module

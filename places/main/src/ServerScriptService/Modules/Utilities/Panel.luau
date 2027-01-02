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
const ROW_BUTTON_WIDTH = 110
const CONFIRM_SECONDS = 4
const DARK_TEXT = Color3.fromRGB(8, 24, 28)

-- A quiet option isn't the row's main one.
export type Option = { Text: string, OnPressed: () -> (), IsQuiet: boolean? }

const Module = {}

-- The palette in the owner's UI guide.
Module.PanelColor = Color3.fromHex("101923")
Module.TileColor = Color3.fromHex("17242E")
Module.BorderColor = Color3.fromHex("31414B")
Module.TextColor = Color3.fromHex("F2F5F5")
Module.MutedColor = Color3.fromHex("A5B4BE")
Module.MoneyColor = Color3.fromHex("EBCB93")
-- The main action, or the open tab.
Module.AccentColor = Color3.fromHex("39D6C7")
-- The chosen row or tile in a list.
Module.SelectedColor = Color3.fromHex("14433F")
Module.DangerColor = Color3.fromHex("FF6B64")
Module.OffColor = Color3.fromHex("121C25")
Module.Font = Enum.Font.BuilderSansMedium
Module.BoldFont = Enum.Font.BuilderSansBold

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
-- Buttons that wait for a second press, and what they said before.
local confirming = {} :: { [TextButton]: string? }

function Module.create(className: string, properties: { [string]: any }, parent: Instance?): any
	local instance = Instance.new(className) :: any
	for name, value in properties do
		instance[name] = value
	end
	instance.Parent = parent
	return instance
end

-- For labels with RichText on.
function Module.tint(text: string, color: Color3): string
	return `<font color="#{color:ToHex()}">{text}</font>`
end

-- A button's text and outline follow its background color, so a screen only sets that.
function Module.createButton(text: string, size: UDim2, parent: Instance): TextButton
	local button = Module.create("TextButton", {
		Text = text,
		Size = size,
		BackgroundColor3 = Module.AccentColor,
		TextSize = 18,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Module.BoldFont,
	}, parent)
	Module.create("UICorner", { CornerRadius = UDim.new(0, 6) }, button)
	local stroke = Module.create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		-- Lists would cut off an outline around the outside.
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
	}, button)
	local function dress()
		local color = button.BackgroundColor3
		local isBright = color == Module.AccentColor or color == Module.DangerColor
		local isSelected = color == Module.SelectedColor
		button.TextColor3 = if isBright
			then DARK_TEXT
			elseif color == Module.OffColor then Module.MutedColor
			else Module.TextColor
		stroke.Enabled = not isBright
		stroke.Color = if isSelected then Module.AccentColor else Module.BorderColor
		stroke.Thickness = if isSelected then 2 else 1
	end
	button:GetPropertyChangedSignal("BackgroundColor3"):Connect(dress)
	dress()
	return button
end

--[[
	Call it when the button is pressed. The first press only asks the question, and a
	second one soon after runs onConfirmed, so that one stray tap can't.
]]
function Module.confirm(button: TextButton, question: string, onConfirmed: () -> ())
	local text = confirming[button]
	if text then
		confirming[button] = nil
		button.Text = text
		onConfirmed()
		return
	end
	local oldText = button.Text
	confirming[button] = oldText
	button.Text = question
	task.delay(CONFIRM_SECONDS, function()
		if confirming[button] then
			confirming[button] = nil
			button.Text = oldText
		end
	end)
end

-- A raised box, such as a row in a list.
function Module.createCard(properties: { [string]: any }, parent: Instance): Frame
	local card = Module.create("Frame", { BackgroundColor3 = Module.TileColor })
	for name, value in properties do
		card[name] = value
	end
	Module.create("UICorner", { CornerRadius = UDim.new(0, 6) }, card)
	Module.create("UIStroke", {
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		Color = Module.BorderColor,
	}, card)
	card.Parent = parent
	return card
end

function Module.createLabel(properties: { [string]: any }, parent: Instance): TextLabel
	local label = Module.create("TextLabel", {
		BackgroundTransparency = 1,
		TextColor3 = Module.TextColor,
		TextSize = 16,
		TextWrapped = true,
		Font = Module.Font,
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
		ScrollBarImageColor3 = Module.AccentColor,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Selectable = false,
	}, parent)
end

-- A row in a list: a title, a line of detail, and buttons.
function Module.createRow(
	parent: Instance,
	order: number,
	title: string,
	detail: string,
	options: { Option }
)
	local row = Module.createCard({
		Size = UDim2.new(1, -10, 0, 58),
		LayoutOrder = order,
	}, parent)
	local textWidth = -24 - #options * (ROW_BUTTON_WIDTH + 6)
	for index, text in { title, detail } do
		Module.createLabel({
			Text = text,
			Position = UDim2.fromOffset(12, if index == 1 then 8 else 30),
			Size = UDim2.new(1, textWidth, 0, 20),
			TextSize = if index == 1 then 18 else 14,
			TextColor3 = if index == 1 then Module.TextColor else Module.MutedColor,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)
	end
	for index, option in options do
		local button = Module.createButton(option.Text, UDim2.fromOffset(ROW_BUTTON_WIDTH, 44), row)
		-- Names say which button a controller was on when the page is drawn again.
		button.Name = `{order}{option.Text}`
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -7 - (#options - index) * (ROW_BUTTON_WIDTH + 6), 0.5, 0)
		if option.IsQuiet then
			button.BackgroundColor3 = Module.TileColor
		end
		button.Activated:Connect(option.OnPressed)
	end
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
		BackgroundTransparency = 0.04,
	}, gui)
	Module.create("UICorner", { CornerRadius = UDim.new(0, 10) }, root)
	Module.create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = Module.BorderColor,
		Thickness = 2,
	}, root)
	Module.create("Frame", {
		Name = "Divider",
		Position = UDim2.fromOffset(12, 55),
		Size = UDim2.new(1, -24, 0, 1),
		BackgroundColor3 = Module.BorderColor,
		BorderSizePixel = 0,
	}, root)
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

--!strict

const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const RobberyClientService = require("../SystemPackage/RobberyClientService")
const RobberyTypes = require("../SystemPackage/RobberyTypes")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const PANEL_SIZE = Vector2.new(480, 372)
const MARGIN, SLOT, BUTTON = 16, 50, 100
-- Told apart by shape as well as color.
const SHAPES = {
	{ Text = "■", Color = Panel.AccentColor },
	{ Text = "▲", Color = Color3.fromHex("FF7DB8") },
	{ Text = "◆", Color = Color3.fromHex("FFD84D") },
	{ Text = "●", Color = Color3.fromHex("B98AFF") },
}

local Module = {}

local function buildAsync()
	local panel = Panel.newAsync("Robbery", PANEL_SIZE)
	local root = panel.Root
	local left, right = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
	local title = Panel.createLabel({
		Position = UDim2.fromOffset(MARGIN, 8),
		Size = UDim2.fromOffset(380, 44),
		TextSize = 21,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Panel.BoldFont,
		TextXAlignment = left,
	}, root)
	local hint = Panel.createLabel({
		Position = UDim2.fromOffset(MARGIN, 60),
		Size = UDim2.new(1, -2 * MARGIN, 0, 24),
		TextSize = 18,
		Font = Panel.BoldFont,
	}, root)
	local row = Panel.createCard({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 88),
		Size = UDim2.fromOffset(6 * SLOT + 12, SLOT + 6),
	}, root)
	Panel.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)
	local function addStatus(alignment: Enum.TextXAlignment): TextLabel
		return Panel.createLabel({
			RichText = true,
			Position = UDim2.fromOffset(MARGIN, 262),
			Size = UDim2.new(1, -2 * MARGIN, 0, 24),
			TextSize = 18,
			TextXAlignment = alignment,
		}, root)
	end
	local timeLabel, progressLabel = addStatus(left), addStatus(right)
	local leaveButton = Panel.createButton("", UDim2.new(1, -2 * MARGIN, 0, 52), root)
	leaveButton.Position = UDim2.fromOffset(MARGIN, 300)
	leaveButton.BackgroundColor3 = Panel.DangerColor

	local view = nil :: RobberyTypes.View?
	local typed = {} :: { number }
	local buttons = {} :: { TextButton }

	local function isHidden(): boolean
		return view ~= nil and workspace:GetServerTimeNow() >= view.HiddenAt
	end

	local function renderRow()
		for _, child in row:GetChildren() do
			if child:IsA("TextLabel") then
				child:Destroy()
			end
		end
		if not view then
			return
		end
		local isTurn = isHidden()
		for index, shape in view.Pattern do
			local shown = SHAPES[if isTurn then typed[index] else shape]
			Panel.createLabel({
				Text = if shown then shown.Text else "?",
				Size = UDim2.fromOffset(SLOT, SLOT),
				LayoutOrder = index,
				TextSize = 34,
				TextWrapped = false,
				TextColor3 = if shown then shown.Color else Panel.MutedColor,
			}, row)
		end
		hint.Text = if isTurn then "Your turn. Repeat the pattern." else "Remember the pattern"
		hint.TextColor3 = if isTurn then Panel.AccentColor else Panel.TextColor
		for index, button in buttons do
			button.BackgroundColor3 = if isTurn then Panel.TileColor else Panel.OffColor
			button.Text = if isTurn
				then Panel.tint(SHAPES[index].Text, SHAPES[index].Color)
				else SHAPES[index].Text
		end
	end

	for index, shape in SHAPES do
		local button = Panel.createButton(shape.Text, UDim2.fromOffset(BUTTON, BUTTON), root)
		button.Name = `Shape{index}`
		button.Position = UDim2.fromOffset(
			(PANEL_SIZE.X - 4 * BUTTON - 3 * 10) / 2 + (index - 1) * (BUTTON + 10),
			154
		)
		button.TextSize = 54
		button.RichText = true
		button.Activated:Connect(function()
			if not view or not isHidden() or #typed >= #view.Pattern then
				return
			end
			table.insert(typed, index)
			renderRow()
			if #typed == #view.Pattern then
				RobberyClientService:Answer(typed)
			end
		end)
		buttons[index] = button
	end

	panel.OnClosed = function()
		if view then
			view = nil
			RobberyClientService:Stop()
		end
	end
	leaveButton.Activated:Connect(function()
		panel:Close()
	end)

	RobberyClientService:ObserveChanged(function(newView)
		view = newView
		typed = {}
		if not newView then
			panel:Close()
			return
		end
		title.Text = `🎭 {newView.Name}`
		progressLabel.Text = `Pattern {Panel.tint(
			`{newView.Round}/{newView.RoundCount}`,
			Panel.AccentColor
		)}   {Panel.tint(formatMoney(newView.Take), Panel.MoneyColor)} of {formatMoney(
			newView.Reward
		)}`
		leaveButton.Text = if newView.Take > 0
			then `Run with {formatMoney(newView.Take)}`
			else "Walk away"
		renderRow()
		if not panel:IsOpen() then
			panel:Open(
				buttons[1],
				{ Position = newView.Position, Distance = RobberyTypes.Distance }
			)
		end
	end)
	local wasHidden = false
	while true do
		task.wait(0.1)
		if view then
			local leftOver = math.max(view.EndsAt - workspace:GetServerTimeNow(), 0)
			timeLabel.Text = `⏱ {Panel.tint(
				string.format("0:%02d", math.ceil(leftOver)),
				if leftOver < 10 then Panel.DangerColor else Panel.TextColor
			)}`
			if isHidden() ~= wasHidden then
				renderRow()
			end
			wasHidden = isHidden()
		end
	end
end

function Module:Init()
	task.spawn(buildAsync)
end

return Module

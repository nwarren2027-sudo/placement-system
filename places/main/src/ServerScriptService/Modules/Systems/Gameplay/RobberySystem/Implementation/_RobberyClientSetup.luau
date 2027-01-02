--!strict

const Players = game:GetService("Players")

const HudClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/HudClientService"
)
const NoticeClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NoticeClientService"
)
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

const FACE = 88
-- Where a job's box goes, which a robber never has at the same time.
const TRACKER_SIZE, TRACKER_OFFSET = Vector2.new(262, 92), Vector2.new(146, 0)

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
		Size = UDim2.fromOffset(9 * SLOT + 6, SLOT + 6),
	}, root)
	Panel.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)
	-- Shown instead of the pattern while a crew gathers.
	local team = Panel.create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 104),
		Size = UDim2.new(1, 0, 0, FACE + 30),
		Visible = false,
	}, root)
	Panel.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, team)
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
	local mainButton = Panel.createButton("", UDim2.new(1, -2 * MARGIN, 0, 52), root)
	mainButton.Position = UDim2.fromOffset(MARGIN, 300)

	local view = nil :: RobberyTypes.View?
	local typed = {} :: { number }
	local buttons = {} :: { TextButton }

	local function isHidden(): boolean
		return view ~= nil and workspace:GetServerTimeNow() >= view.HiddenAt
	end

	local function isLeader(): boolean
		return view ~= nil and view.Crew[1].UserId == Players.LocalPlayer.UserId
	end

	-- Who presses this shape of the pattern.
	local function getTurn(index: number): { Name: string, UserId: number }?
		return view and view.Crew[RobberyTypes.getTurn(index, view.Round, #view.Crew)]
	end

	local function isMine(index: number): boolean
		local member = getTurn(index)
		return member ~= nil and member.UserId == Players.LocalPlayer.UserId
	end

	local function clear(parent: Instance)
		for _, child in parent:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function renderPattern()
		clear(row)
		if not view then
			return
		end
		local isTurn = isHidden()
		local isCrew = #view.Crew > 1
		for index, shape in view.Pattern do
			local shown = SHAPES[if isTurn then typed[index] else shape]
			local label = Panel.createLabel({
				Text = if shown then shown.Text else "?",
				Size = UDim2.fromOffset(SLOT, SLOT),
				LayoutOrder = index,
				TextSize = 34,
				TextWrapped = false,
				TextColor3 = if shown then shown.Color else Panel.MutedColor,
			}, row)
			if isCrew and isMine(index) then
				label.BackgroundTransparency = 0
				label.BackgroundColor3 = Panel.SelectedColor
				Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, label)
				Panel.create("UIStroke", {
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					BorderStrokePosition = Enum.BorderStrokePosition.Inner,
					Color = Panel.AccentColor,
					Thickness = 2,
				}, label)
			elseif isCrew then
				label.TextTransparency = 0.5
			end
		end
		local nextMember = getTurn(#typed + 1)
		local canPress = isTurn and isMine(#typed + 1)
		hint.Text = if not isTurn and isCrew
			then "Remember the shapes in your boxes"
			elseif not isTurn then "Remember the pattern"
			elseif canPress and isCrew then "Your turn!"
			elseif canPress then "Your turn. Repeat the pattern."
			else `{nextMember and nextMember.Name}'s turn`
		hint.TextColor3 = if canPress then Panel.AccentColor else Panel.TextColor
		for index, button in buttons do
			button.BackgroundColor3 = if canPress then Panel.TileColor else Panel.OffColor
			button.Text = if canPress
				then Panel.tint(SHAPES[index].Text, SHAPES[index].Color)
				else SHAPES[index].Text
		end
	end

	local function renderTeam()
		clear(team)
		if not view then
			return
		end
		hint.Text = `👥 Team {#view.Crew}/{view.MaxCrew}. Up to {formatMoney(view.Reward)} each!`
			.. if view.Difficulty then ` ({view.Difficulty})` else ""
		hint.TextColor3 = Panel.TextColor
		for index = 1, view.MaxCrew do
			local member = view.Crew[index]
			local holder = Panel.create("Frame", {
				BackgroundTransparency = 1,
				LayoutOrder = index,
				Size = UDim2.fromOffset(FACE, FACE + 30),
			}, team)
			local card = Panel.createCard({ Size = UDim2.fromOffset(FACE, FACE) }, holder)
			if member then
				Panel.create("ImageLabel", {
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 1),
					Image = `rbxthumb://type=AvatarHeadShot&id={member.UserId}&w=150&h=150`,
				}, card)
			end
			Panel.createLabel({
				Text = if not member
					then "Free"
					elseif index == 1 then `👑 {member.Name}`
					else member.Name,
				Position = UDim2.fromOffset(-4, FACE + 4),
				Size = UDim2.fromOffset(FACE + 8, 22),
				TextWrapped = false,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextColor3 = if member then Panel.TextColor else Panel.MutedColor,
			}, holder)
		end
	end

	local function render()
		if not view then
			return
		end
		local isGathering = view.Step == "Gather"
		team.Visible = isGathering
		for _, item in { row, timeLabel, progressLabel, table.unpack(buttons) } :: { GuiObject } do
			item.Visible = not isGathering
		end
		title.Text = `🎭 {view.Name}`
		if isGathering then
			renderTeam()
			local isReady = #view.Crew >= view.MinCrew
			mainButton.BackgroundColor3 = if isLeader() and isReady
				then Panel.AccentColor
				else Panel.OffColor
			mainButton.Text = if not isReady
				then `Waiting for {view.MinCrew - #view.Crew} more`
				elseif isLeader() then "Start"
				else `Waiting for {view.Crew[1].Name} to start`
			return
		end
		-- A bank's patterns only open the way to the money.
		local money = if view.Difficulty
			then ""
			else `   {Panel.tint(formatMoney(view.Take), Panel.MoneyColor)} of {formatMoney(
				view.Reward
			)}`
		progressLabel.Text =
			`Pattern {Panel.tint(`{view.Round}/{view.RoundCount}`, Panel.AccentColor)}{money}`
		mainButton.BackgroundColor3 = Panel.DangerColor
		mainButton.Text = if not isLeader()
			then "Leave the crew"
			elseif view.Take == 0 then "Walk away"
			elseif #view.Crew > 1 then `Everyone runs with {formatMoney(view.Take)}`
			else `Run with {formatMoney(view.Take)}`
		renderPattern()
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
			if not view or not isHidden() or #typed >= #view.Pattern or not isMine(#typed + 1) then
				return
			end
			-- Shown at once. The server sends this only to the others.
			table.insert(typed, index)
			renderPattern()
			RobberyClientService:Press(index)
		end)
		buttons[index] = button
	end

	panel.OnClosed = function()
		if view then
			view = nil
			RobberyClientService:Stop()
		end
	end
	mainButton.Activated:Connect(function()
		if view and view.Step == "Gather" then
			if isLeader() and #view.Crew >= view.MinCrew then
				RobberyClientService:Begin()
			end
			return
		end
		panel:Close()
	end)

	RobberyClientService:ObserveChanged(function(newView)
		local isPuzzle = newView and (newView.Step == "Gather" or newView.Step == "Pattern")
		view = if isPuzzle then newView else nil
		if not newView or not isPuzzle then
			panel:Close()
			return
		end
		typed = table.move(newView.Pattern, 1, newView.Typed, 1, {})
		render()
		if not panel:IsOpen() then
			panel:Open(
				if newView.Step == "Gather" then mainButton else buttons[1],
				{ Position = newView.Position, Distance = RobberyTypes.Distance }
			)
		end
	end)
	local wasHidden = false
	while true do
		task.wait(0.1)
		if view and view.Step == "Pattern" then
			local leftOver = math.max(view.EndsAt - workspace:GetServerTimeNow(), 0)
			timeLabel.Text = `⏱ {Panel.tint(
				string.format("0:%02d", math.ceil(leftOver)),
				if leftOver < 10 then Panel.DangerColor else Panel.TextColor
			)}`
			if isHidden() ~= wasHidden then
				renderPattern()
			end
			wasHidden = isHidden()
		end
	end
end

-- What to do in a bank once the patterns are done.
local function buildTracker()
	local cluster =
		HudClientService:CreateCluster("HeistTracker", Vector2.zero, TRACKER_SIZE, TRACKER_OFFSET)
	cluster.Visible = false
	NoticeClientService:KeepBelow(cluster)
	cluster.BackgroundColor3 = Panel.PanelColor
	cluster.BackgroundTransparency = 0.1
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 8) }, cluster)
	Panel.create("UIStroke", { Color = Panel.BorderColor, Thickness = 1.5 }, cluster)
	local function addLabel(y: number, height: number, properties: { [string]: any }): TextLabel
		local label = Panel.createLabel(properties, cluster)
		label.Position = UDim2.fromOffset(10, y)
		label.Size = UDim2.new(1, -20, 0, height)
		label.TextXAlignment = Enum.TextXAlignment.Left
		return label
	end
	local title = addLabel(6, 20, { TextSize = 16, Font = Panel.BoldFont })
	local status = addLabel(26, 18, { TextSize = 15, RichText = true })
	local goal = addLabel(46, 40, { TextSize = 16, TextYAlignment = Enum.TextYAlignment.Top })

	local view = nil :: RobberyTypes.View?
	local function update()
		if not view then
			return
		end
		local left = math.ceil(math.max(view.EndsAt - workspace:GetServerTimeNow(), 0))
		local time = Panel.tint(
			string.format("⏱ 0:%02d", left),
			if left < 10 then Panel.DangerColor else Panel.TextColor
		)
		status.Text = if view.Step == "Grab"
			then `{time}   {Panel.tint(formatMoney(view.Take), Panel.MoneyColor)} each`
			else time
	end
	RobberyClientService:ObserveChanged(function(newView)
		local isShown = newView ~= nil and (newView.Step == "Switch" or newView.Step == "Grab")
		cluster.Visible = isShown
		view = if isShown then newView else nil
		if not view then
			return
		end
		title.Text = `🎭 {view.Name}`
		local count = `{view.Done}/{view.Needed}`
		goal.Text = if view.Step == "Switch"
			then `Hack one glowing computer each, all together: {count}`
			elseif view.Done == view.Needed then "That's all of it. Get out of the bank!"
			else `Grab the cash in the vault: {count}. Then get out of the bank!`
		update()
	end)
	task.spawn(function()
		while true do
			task.wait(0.2)
			update()
		end
	end)
end

function Module:Init()
	task.spawn(buildAsync)
	buildTracker()
end

return Module

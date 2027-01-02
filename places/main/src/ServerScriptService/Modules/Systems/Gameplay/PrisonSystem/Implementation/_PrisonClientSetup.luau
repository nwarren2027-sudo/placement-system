--!strict

const Players = game:GetService("Players")

const HudClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/HudClientService"
)
const NavigationClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NavigationClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PrisonCatalog = require("./PrisonCatalog")
const PrisonNetwork = require("../SystemPackage/PrisonNetwork")
const WorkoutRules = require("../SystemPackage/WorkoutRules")

const PANEL_SIZE = Vector2.new(460, 372)
const WORKOUT_SIZE = Vector2.new(420, 236)
const MARGIN = 16
-- Where the alert is shown, which a prisoner never has.
const BOX_SIZE, BOX_OFFSET = Vector2.new(214, 78), Vector2.new(0, 136)
const UPDATE_SECONDS = 0.1

local Module = {}

local player = Players.LocalPlayer

-- How long the player still has, or nil while they are free.
local function getLeft(): number?
	local endsAt = player:GetAttribute("CustodyEndsAt") :: number?
	return if endsAt then math.max(math.ceil(endsAt - workspace:GetServerTimeNow()), 0) else nil
end

local function formatTime(seconds: number): string
	return string.format("%02d:%02d", seconds // 60, seconds % 60)
end

local function requestRelease()
	PrisonNetwork.Request:FireServer("Release")
end

local function addTitle(text: string, root: Instance)
	Panel.createLabel({
		Text = text,
		Position = UDim2.fromOffset(MARGIN, 8),
		Size = UDim2.new(1, -90, 0, 44),
		TextSize = 21,
		TextWrapped = false,
		Font = Panel.BoldFont,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
end

-- The whole story, shown on arrival and when the box is pressed.
local function buildCustodyAsync(): (Panel.Panel, () -> ())
	local panel = Panel.newAsync("Custody", PANEL_SIZE)
	local root = panel.Root
	addTitle("🔒 Custody: Solmare Bay Island Prison", root)
	local function addRow(y: number, text: string): TextLabel
		local card = Panel.createCard({
			Position = UDim2.fromOffset(MARGIN, y),
			Size = UDim2.new(1, -2 * MARGIN, 0, 44),
		}, root)
		Panel.createLabel({
			Text = text,
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(1, -24, 1, 0),
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, card)
		return Panel.createLabel({
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(1, -24, 1, 0),
			TextSize = 20,
			Font = Panel.BoldFont,
			TextXAlignment = Enum.TextXAlignment.Right,
		}, card)
	end
	local time = addRow(66, "⏱ Remaining Time")
	time.TextSize, time.TextColor3 = 28, Panel.AccentColor
	local belongings = addRow(116, "📦 Belongings Return")
	belongings.Text, belongings.TextColor3 = "Upon Release", Panel.MoneyColor
	Panel.createLabel({
		Text = "Leave sooner. Pick one to see the way there:",
		Position = UDim2.fromOffset(MARGIN, 168),
		Size = UDim2.new(1, -2 * MARGIN, 0, 24),
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
	local function addWay(index: number, text: string, name: string, position: Vector3)
		local button = Panel.createButton(text, UDim2.new(0.5, -MARGIN - 4, 0, 46), root)
		button.Name = name
		button.Position = UDim2.new(
			if index % 2 == 1 then 0 else 0.5,
			if index % 2 == 1 then MARGIN else 4,
			0,
			198 + (index - 1) // 2 * 52
		)
		button.BackgroundColor3 = Panel.TileColor
		button.TextSize = 17
		button.Activated:Connect(function()
			NavigationClientService:SetWaypoint({
				Name = name,
				Position = Vector2.new(position.X, position.Z),
			})
			panel:Close()
		end)
	end
	for index, dutyId in PrisonCatalog.DutyOrder do
		local duty = PrisonCatalog.Duties[dutyId] :: any
		local text = `{duty.Icon} {duty.Name}  -{PrisonCatalog.DutySeconds} s`
		addWay(index, text, `{duty.Name} duty`, duty.Position)
	end
	addWay(
		#PrisonCatalog.DutyOrder + 1,
		`🏋️ Bench press  -{PrisonCatalog.WorkoutSeconds} s`,
		"Bench press",
		PrisonCatalog.Benches[1]
	)
	local leaveButton = Panel.createButton("", UDim2.new(1, -2 * MARGIN, 0, 52), root)
	leaveButton.Position = UDim2.fromOffset(MARGIN, 306)
	leaveButton.Activated:Connect(function()
		if getLeft() == 0 then
			requestRelease()
		end
	end)
	return panel,
		function()
			local left = getLeft()
			if not left then
				panel:Close()
				return
			end
			time.Text = formatTime(left)
			leaveButton.BackgroundColor3 = if left == 0 then Panel.AccentColor else Panel.OffColor
			leaveButton.Text = if left == 0 then "🌴 Return to City" else "🔒 Return to City"
		end
end

local function showCustodyAsync()
	local cluster =
		HudClientService:CreateCluster("Custody", Vector2.new(1, 0), BOX_SIZE, BOX_OFFSET)
	cluster.Visible = false
	local box = Panel.createButton("", UDim2.fromScale(1, 1), cluster)
	box.BackgroundColor3 = Panel.PanelColor
	box.BackgroundTransparency = 0.1
	local function addLabel(y: number, height: number, properties: { [string]: any }): TextLabel
		local label = Panel.createLabel(properties, box)
		label.Position = UDim2.fromOffset(10, y)
		label.Size = UDim2.new(1, -20, 0, height)
		label.TextXAlignment = Enum.TextXAlignment.Left
		return label
	end
	local title = addLabel(6, 24, { TextSize = 18, Font = Panel.BoldFont })
	local time = addLabel(4, 28, { TextSize = 24, Font = Panel.BoldFont })
	time.TextXAlignment = Enum.TextXAlignment.Right
	time.TextColor3 = Panel.AccentColor
	local hint = addLabel(34, 38, { TextSize = 15, TextYAlignment = Enum.TextYAlignment.Top })

	local panel, update = buildCustodyAsync()
	box.Activated:Connect(function()
		if getLeft() == 0 then
			requestRelease()
		else
			panel:Open()
		end
	end)
	local wasHeld = false
	while true do
		task.wait(UPDATE_SECONDS)
		local left = getLeft()
		cluster.Visible = left ~= nil
		update()
		if left then
			title.Text = if left == 0 then "🌴 Time's up!" else "🔒 CUSTODY"
			time.Text = if left == 0 then "" else formatTime(left)
			hint.Text = if left == 0
				then "Press here to return to the city"
				else "Press here for ways to leave sooner"
			-- Once the player can see where they are.
			if not wasHeld and not player:GetAttribute("IsMoving") then
				local character = player.Character
				if character and PrisonCatalog.isInside(character:GetPivot().Position) then
					wasHeld = true
					panel:Open()
				end
			end
		else
			wasHeld = false
		end
	end
end

local function showWorkoutAsync()
	local panel = Panel.newAsync("Workout", WORKOUT_SIZE)
	local root = panel.Root
	addTitle("🏋️ Bench Press", root)
	local hint = Panel.createLabel({
		Position = UDim2.fromOffset(MARGIN, 62),
		Size = UDim2.new(1, -2 * MARGIN, 0, 26),
		TextSize = 18,
		RichText = true,
		Font = Panel.BoldFont,
	}, root)
	local bar = Panel.createCard({
		Position = UDim2.fromOffset(MARGIN, 98),
		Size = UDim2.new(1, -2 * MARGIN, 0, 40),
	}, root)
	local zone = Panel.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromScale(WorkoutRules.Zone, 1),
		BackgroundColor3 = Panel.SelectedColor,
		BorderSizePixel = 0,
	}, bar)
	Panel.create("UIStroke", { Color = Panel.AccentColor, Thickness = 2 }, zone)
	local marker = Panel.create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.new(0, 6, 1, 0),
		BackgroundColor3 = Panel.TextColor,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, bar)
	local button = Panel.createButton("Lift!", UDim2.new(1, -2 * MARGIN, 0, 64), root)
	button.Position = UDim2.fromOffset(MARGIN, 154)
	button.TextSize = 24

	local view = nil :: WorkoutRules.View?
	local isWaiting = false
	button.Activated:Connect(function()
		if view and not isWaiting then
			isWaiting = true
			local elapsed = workspace:GetServerTimeNow() - view.StartedAt
			PrisonNetwork.Request:FireServer("Lift", elapsed)
		end
	end)
	panel.OnClosed = function()
		if view then
			view = nil
			PrisonNetwork.Request:FireServer("Stop")
		end
	end
	PrisonNetwork.Workout.OnClientEvent:Connect(function(newView: WorkoutRules.View?)
		view = newView
		isWaiting = false
		if not newView then
			panel:Close()
			return
		end
		local count = Panel.tint(`{newView.Reps}/{newView.RepCount}`, Panel.AccentColor)
		hint.Text = if newView.WasGood == nil
			then "Press while the marker is in the middle"
			elseif newView.WasGood then `💪 Good lift! {count}`
			else `Missed. Aim for the middle. {count}`
		if not panel:IsOpen() then
			panel:Open(button, { Position = newView.Position, Distance = WorkoutRules.Distance })
		end
	end)
	while true do
		task.wait()
		-- It stays where the player pressed until the answer is here.
		if view and not isWaiting then
			local elapsed = math.max(workspace:GetServerTimeNow() - view.StartedAt, 0)
			marker.Position = UDim2.fromScale(WorkoutRules.getMarker(view.Reps, elapsed), 0)
		end
	end
end

function Module:Init()
	task.spawn(showCustodyAsync)
	task.spawn(showWorkoutAsync)
end

return Module

--!strict

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")
const RunService = game:GetService("RunService")

const HudClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/HudClientService"
)
const JobCatalog = require("./JobCatalog")
const JobClientService = require("../SystemPackage/JobClientService")
const MapData = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/Implementation/MapData"
)
const NavigationClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NavigationClientService"
)
const NoticeClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NoticeClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PhoneClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/PhoneClientService"
)
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const PANEL_SIZE = Vector2.new(560, 364)
const BOARD_DISTANCE = 15
const APP_NAME = "Jobs"
const TRACKER_SIZE = Vector2.new(262, 108)
-- Beside the minimap.
const TRACKER_OFFSET = Vector2.new(146, 0)
const CONFIRM_SECONDS = 4
const CARRYING_TAG, MARKER_TAG = "CarryingWork", "JobMarker"
const ARM_LIFT = CFrame.Angles(math.rad(75), 0, 0)
-- From someone standing at a spot to the ground under them.
const STAND_HEIGHT = 3
const RING_SIZES = { Use = 5, Fish = 5, Drive = 30 }
const ARROW_DISTANCE = 120

local Module = {}

local player = Players.LocalPlayer

local function getJob(jobId: string): JobCatalog.Job
	return JobCatalog.Jobs[jobId] :: JobCatalog.Job
end

local function getPayText(job: JobCatalog.Job): string
	const pay = Panel.tint(job.PayText or formatMoney(job.Pay), Panel.MoneyColor)
	return if job.Tip then `{pay}  +{formatMoney(job.Tip)} tip` else pay
end

-- A second press quits, so that one stray tap can't throw away a run.
local function connectQuit(button: TextButton)
	local confirmUntil = 0
	button.Activated:Connect(function()
		if os.clock() < confirmUntil then
			confirmUntil = 0
			button.Text = "Quit"
			JobClientService:Quit()
			return
		end
		confirmUntil = os.clock() + CONFIRM_SECONDS
		button.Text = "Sure?"
		task.delay(CONFIRM_SECONDS + 0.1, function()
			if os.clock() >= confirmUntil then
				button.Text = "Quit"
			end
		end)
	end)
end

local function addJobRow(list: Instance, order: number, id: string, canStart: boolean)
	const job = getJob(id)
	const row = Panel.createCard({ Size = UDim2.new(1, -10, 0, 60), LayoutOrder = order }, list)
	const icon = Panel.createLabel({
		Text = job.Icon,
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(44, 44),
		BackgroundTransparency = 0,
		BackgroundColor3 = Panel.SelectedColor,
		TextSize = 26,
	}, row)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, icon)
	const right = if canStart then 118 else 12
	local function addText(text: string, y: number, properties: { [string]: any })
		const label = Panel.createLabel(properties, row)
		label.Text = text
		label.Position = UDim2.fromOffset(64, y)
		label.Size = UDim2.new(1, -64 - right, 0, 20)
		label.TextWrapped = false
		label.TextTruncate = Enum.TextTruncate.AtEnd
	end
	const left = Enum.TextXAlignment.Left
	addText(job.Name, 9, { TextSize = 18, Font = Panel.BoldFont, TextXAlignment = left })
	addText(getPayText(job), 9, {
		TextSize = 17,
		RichText = true,
		Font = Panel.BoldFont,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	addText(job.Description, 31, {
		TextSize = 14,
		TextColor3 = Panel.MutedColor,
		TextXAlignment = left,
	})
	if not canStart then
		return
	end
	const view = JobClientService:GetView()
	const isCurrent = view ~= nil and view.JobId == id
	const button =
		Panel.createButton(if isCurrent then "Quit" else "Start", UDim2.fromOffset(98, 44), row)
	button.Name = `{order}Start`
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.new(1, -8, 0.5, 0)
	if isCurrent then
		button.BackgroundColor3 = Panel.TileColor
		connectQuit(button)
	else
		button.Activated:Connect(function()
			JobClientService:StartShift(id)
		end)
	end
end

local function addJobs(list: Instance, canStart: boolean)
	for index, entry in JobCatalog.getSorted() do
		addJobRow(list, 10 + index, entry.Id, canStart)
	end
end

local function buildBoardAsync()
	const panel = Panel.newAsync("JobBoard", PANEL_SIZE)
	const root = panel.Root
	Panel.createLabel({
		Text = "📋  Job Board",
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.fromOffset(300, 44),
		TextSize = 22,
		Font = Panel.BoldFont,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
	const list = Panel.createList(UDim2.fromOffset(12, 66), UDim2.new(1, -18, 1, -78), root)
	Panel.create("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, list)
	local function render()
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		addJobs(list, true)
	end
	JobClientService:ObserveOpened(function(position)
		render()
		panel:Open(
			list:FindFirstChild("11Start", true) :: GuiObject?,
			{ Position = position, Distance = BOARD_DISTANCE }
		)
	end)
	local lastJobId = nil :: string?
	JobClientService:ObserveChanged(function()
		const view = JobClientService:GetView()
		const jobId = view and view.JobId
		if jobId ~= lastJobId then
			lastJobId = jobId
			panel:Close()
		end
	end)
end

local function showNearestBoard()
	const character = player.Character
	const position = if character then character:GetPivot().Position else Vector3.zero
	local nearest, nearestDistance = nil :: Vector2?, math.huge
	for _, place in MapData.Places do
		const distance = (Vector2.new(place.X, place.Z) - Vector2.new(position.X, position.Z)).Magnitude
		if place.Kind == "Jobs" and distance < nearestDistance then
			nearest, nearestDistance = Vector2.new(place.X, place.Z), distance
		end
	end
	if nearest then
		NavigationClientService:SetWaypoint({ Name = "Job board", Position = nearest })
	end
end

local function addPhoneApp()
	PhoneClientService:AddApp({
		Name = APP_NAME,
		Icon = "💼",
		Order = 3.5,
		Render = function(page)
			const view = JobClientService:GetView()
			if view then
				const job = getJob(view.JobId)
				Panel.createRow(page, 1, `{job.Icon} {job.Name}`, view.Text, {
					{
						Text = "Show me",
						OnPressed = function()
							NavigationClientService:SetWaypoint({
								Name = view.Place,
								Position = Vector2.new(view.Position.X, view.Position.Z),
								IsQuiet = true,
							})
						end,
					},
				})
			else
				Panel.createRow(
					page,
					1,
					"Start work at a job board",
					"There's one at every garage.",
					{
						{ Text = "Show me", OnPressed = showNearestBoard },
					}
				)
			end
			addJobs(page, false)
		end,
	})
end

-- A glowing ring on the ground where the next step is, and an arrow over it.
local function createBeacon(): (Model, BasePart)
	const beacon = Instance.new("Model")
	beacon.Name = "JobBeacon"
	const ring = Panel.create("Part", {
		Name = "Ring",
		Shape = Enum.PartType.Cylinder,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Color = Panel.AccentColor,
		Material = Enum.Material.Neon,
		Transparency = 0.8,
	}, beacon) :: BasePart
	const gui = Panel.create("BillboardGui", {
		Size = UDim2.fromOffset(40, 40),
		StudsOffsetWorldSpace = Vector3.yAxis * 6.5,
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = ARROW_DISTANCE,
	}, ring)
	Panel.createLabel({
		Text = "▼",
		Size = UDim2.fromScale(1, 1),
		TextColor3 = Panel.AccentColor,
		TextStrokeTransparency = 0.2,
		TextSize = 34,
	}, gui)
	return beacon, ring
end

local function buildTracker()
	const cluster =
		HudClientService:CreateCluster("JobTracker", Vector2.zero, TRACKER_SIZE, TRACKER_OFFSET)
	cluster.Visible = false
	NoticeClientService:KeepBelow(cluster)
	cluster.BackgroundColor3 = Panel.PanelColor
	cluster.BackgroundTransparency = 0.1
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 8) }, cluster)
	Panel.create("UIStroke", { Color = Panel.BorderColor, Thickness = 1.5 }, cluster)
	local function addText(position: UDim2, size: UDim2, properties: { [string]: any }): TextLabel
		const label = Panel.createLabel(properties, cluster)
		label.Position = position
		label.Size = size
		label.TextXAlignment = Enum.TextXAlignment.Left
		return label
	end
	const title = addText(UDim2.fromOffset(10, 6), UDim2.new(1, -82, 0, 20), {
		TextSize = 16,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Panel.BoldFont,
	})
	const pay = addText(UDim2.fromOffset(10, 25), UDim2.new(1, -82, 0, 16), {
		TextSize = 14,
		RichText = true,
		TextWrapped = false,
		TextColor3 = Panel.MutedColor,
	})
	const text = addText(UDim2.fromOffset(10, 51), UDim2.new(1, -20, 0, 36), {
		TextSize = 16,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	const quit = Panel.createButton("Quit", UDim2.fromOffset(66, 44), cluster)
	quit.Position = UDim2.new(1, -71, 0, 5)
	quit.TextSize = 15
	quit.BackgroundColor3 = Panel.TileColor
	quit.Selectable = false
	connectQuit(quit)
	const bar = Panel.create("Frame", {
		Position = UDim2.new(0, 10, 1, -14),
		Size = UDim2.new(1, -20, 0, 6),
		BackgroundColor3 = Panel.BorderColor,
		BorderSizePixel = 0,
	}, cluster) :: Frame
	Panel.create("UICorner", { CornerRadius = UDim.new(1, 0) }, bar)
	const fill = Panel.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Panel.AccentColor,
		BorderSizePixel = 0,
	}, bar) :: Frame
	Panel.create("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)

	const beacon, ring = createBeacon()
	local phaseStart = 0
	local lastPosition = nil :: Vector3?

	local function update()
		const view = JobClientService:GetView()
		if not view then
			return
		end
		const now = workspace:GetServerTimeNow()
		const job = getJob(view.JobId)
		const left = if view.TipUntil then view.TipUntil - now else 0
		const tip = if view.Tip and left > 0
			then `   +{formatMoney(view.Tip)} tip, {math.floor(left / 60)}:{string.format(
				"%02d",
				math.floor(left % 60)
			)}`
			else ""
		const limit = if view.LimitUntil then math.max(view.LimitUntil - now, 0) else 0
		const limitText = if view.LimitUntil
			then `   ⏱ {math.floor(limit / 60)}:{string.format("%02d", math.floor(limit % 60))}`
			else ""
		title.Text = `{job.Icon} {job.Name}`
		const reward = if view.Pay > 0 then formatMoney(view.Pay) else job.PayText or ""
		pay.Text = Panel.tint(reward, Panel.MoneyColor) .. tip .. limitText
		text.Text = if view.Phase == "Waiting"
			then "Wait for a bite..."
			elseif view.Phase == "Bite" then "A bite! Reel it in now!"
			else view.Text
		text.TextColor3 = if view.Phase == "Bite" then Panel.AccentColor else Panel.TextColor
		-- While work is under way the bar shows it. Otherwise it shows the whole run.
		const seconds = if view.PhaseUntil then view.PhaseUntil - phaseStart else 0
		const share = if seconds > 0
			then (now - phaseStart) / seconds
			else (view.Index - 1) / view.Count
		fill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
		fill.BackgroundColor3 = if seconds > 0 then Panel.MoneyColor else Panel.AccentColor
	end

	JobClientService:ObserveChanged(function()
		const view = JobClientService:GetView()
		cluster.Visible = view ~= nil
		PhoneClientService:Refresh(APP_NAME)
		if not view then
			beacon.Parent = nil
			if lastPosition then
				NavigationClientService:SetWaypoint(nil)
			end
			lastPosition = nil
			return
		end
		phaseStart = workspace:GetServerTimeNow()
		if view.Position ~= lastPosition then
			lastPosition = view.Position
			const width = RING_SIZES[view.Kind]
			ring.Size = Vector3.new(0.3, width, width)
			ring.CFrame = CFrame.new(view.Position - Vector3.yAxis * (STAND_HEIGHT - 0.1))
				* CFrame.Angles(0, 0, math.pi / 2)
			beacon.Parent = workspace
			NavigationClientService:SetWaypoint({
				Name = view.Place,
				Position = Vector2.new(view.Position.X, view.Position.Z),
				IsQuiet = true,
			})
		end
		update()
	end)
	task.spawn(function()
		while true do
			task.wait(0.1)
			update()
		end
	end)
end

-- Everyone sees everyone's carried boxes, so arms are raised on every screen.
local function raiseArms()
	for _, character in CollectionService:GetTagged(CARRYING_TAG) do
		for _, name in { "Left", "Right" } do
			const arm = character:FindFirstChild(`{name}UpperArm`)
			const shoulder = arm and arm:FindFirstChild(`{name}Shoulder`)
			if shoulder and (shoulder:IsA("Motor6D") or shoulder:IsA("AnimationConstraint")) then
				shoulder.Transform = ARM_LIFT
			end
		end
	end
end

-- Other players' work can't be done by anyone else, so their prompts stay hidden.
local function hideOthersMarker(marker: Instance)
	if marker:GetAttribute("JobOwner") == player.UserId then
		return
	end
	local function hide(item: Instance)
		if item:IsA("ProximityPrompt") then
			item.Enabled = false
		end
	end
	marker.DescendantAdded:Connect(hide)
	for _, item in marker:GetDescendants() do
		hide(item)
	end
end

function Module:Init()
	task.spawn(buildBoardAsync)
	addPhoneApp()
	buildTracker()
	RunService.PreSimulation:Connect(raiseArms)
	CollectionService:GetInstanceAddedSignal(MARKER_TAG):Connect(hideOthersMarker)
	for _, marker in CollectionService:GetTagged(MARKER_TAG) do
		hideOthersMarker(marker)
	end
end

return Module

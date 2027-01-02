--!strict

--[[
	The player's phone: a home screen of apps. An app either runs something, such as
	opening the map, or fills a page inside the phone.
]]

const GuiService = game:GetService("GuiService")
const Lighting = game:GetService("Lighting")

const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const PANEL_SIZE = Vector2.new(560, 364)
-- The home screen is held upright, and an app's page sideways.
const HOME_WIDTH = 264
const TILE_SIZE = 72
const SUNSET = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(74, 66, 128)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(196, 110, 160)),
	ColorSequenceKeypoint.new(0.85, Color3.fromRGB(250, 172, 128)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(70, 60, 104)),
})
-- How tall each building of the skyline on the home screen is.
const SKYLINE = { 18, 30, 24, 46, 34, 62, 40, 54, 28, 38, 20, 26 }
const CLOCK_SECONDS = 1

export type App = {
	Name: string,
	Icon: string,
	Order: number,
	-- Runs instead of a page. Opening another screen closes the phone.
	OnPressed: (() -> ())?,
	-- Fills the app's empty page. Runs again on Refresh.
	Render: ((page: ScrollingFrame) -> ())?,
}

local Module = {}

local apps = {} :: { App }
local panel = nil :: Panel.Panel?
local openApp = nil :: App?
local render = nil :: (() -> ())?

function Module:AddApp(app: App)
	table.insert(apps, app)
	table.sort(apps, function(first, second)
		return first.Order < second.Order
	end)
	if render then
		render()
	end
end

-- Draws an app's page again, if the player is looking at it.
function Module:Refresh(name: string)
	if render and openApp and openApp.Name == name and panel and panel:IsOpen() then
		render()
	end
end

function Module:Toggle()
	if not panel or not render then
		return
	end
	if panel:IsOpen() then
		panel:Close()
		return
	end
	openApp = nil
	panel:Open()
	render()
end

local function getClockText(): string
	local hour, minute = math.floor(Lighting.ClockTime), math.floor(Lighting.ClockTime % 1 * 60)
	local half = if hour < 12 then "AM" else "PM"
	return string.format("%d:%02d %s", (hour - 1) % 12 + 1, minute, half)
end

local function createWallpaper(root: GuiObject): Frame
	local wallpaper = Panel.create("Frame", {
		Name = "Wallpaper",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 0,
	}, root)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 26) }, wallpaper)
	Panel.create("UIGradient", { Color = SUNSET, Rotation = 90 }, wallpaper)
	for index, height in SKYLINE do
		Panel.create("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale((index - 1) / #SKYLINE, 0.88),
			Size = UDim2.new(1 / #SKYLINE, -3, 0, height),
			BackgroundColor3 = Color3.fromRGB(70, 54, 104),
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			ZIndex = 0,
		}, wallpaper)
	end
	return wallpaper
end

local function buildAsync()
	local newPanel = Panel.newAsync("Phone", PANEL_SIZE)
	local root = newPanel.Root;
	(root:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = UDim.new(0, 26)
	local bezel = root:FindFirstChildOfClass("UIStroke") :: UIStroke
	bezel.Color = Color3.fromRGB(10, 14, 20)
	bezel.Thickness = 7
	local divider = root:FindFirstChild("Divider") :: Frame
	-- Everything in a panel is in front of its wallpaper, and the wallpaper in front of it.
	root.ZIndex = 0
	local wallpaper = createWallpaper(root)
	local backButton = Panel.createButton("< Back", UDim2.fromOffset(90, 44), root)
	backButton.Position = UDim2.fromOffset(12, 8)
	backButton.BackgroundColor3 = Panel.TileColor
	local title = Panel.createLabel({
		Size = UDim2.new(1, -224, 0, 44),
		TextSize = 20,
		Font = Panel.BoldFont,
	}, root)
	local function createPage(): ScrollingFrame
		return Panel.createList(UDim2.fromOffset(12, 62), UDim2.new(1, -24, 1, -74), root)
	end
	local home = createPage()
	Panel.create("UIGridLayout", {
		CellSize = UDim2.fromOffset(TILE_SIZE, TILE_SIZE),
		CellPadding = UDim2.fromOffset(8, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, home)
	local page = createPage()

	local function focusFirst(parent: Instance)
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(root) then
			GuiService.SelectedObject = parent:FindFirstChildWhichIsA("TextButton", true)
				or backButton
		end
	end

	local newRender: () -> ()
	function newRender()
		const SHOWN = openApp
		home.Visible = not SHOWN
		page.Visible = SHOWN ~= nil
		backButton.Visible = SHOWN ~= nil
		wallpaper.Visible = not SHOWN
		divider.Visible = SHOWN ~= nil
		root.Size = UDim2.fromOffset(if SHOWN then PANEL_SIZE.X else HOME_WIDTH, PANEL_SIZE.Y)
		title.Position = UDim2.fromOffset(if SHOWN then 112 else 20, 8)
		title.Size = UDim2.new(1, if SHOWN then -224 else -90, 0, 44)
		title.TextXAlignment = if SHOWN
			then Enum.TextXAlignment.Center
			else Enum.TextXAlignment.Left
		title.Text = if SHOWN then `{SHOWN.Icon} {SHOWN.Name}` else getClockText()
		if not SHOWN then
			for _, child in home:GetChildren() do
				if child:IsA("TextButton") then
					child:Destroy()
				end
			end
			for order, app in apps do
				local tile = Panel.createButton("", UDim2.new(), home)
				tile.Name = app.Name
				tile.LayoutOrder = order
				tile.BackgroundColor3 = Panel.PanelColor
				Panel.createLabel({
					Text = app.Icon,
					TextSize = 30,
					Size = UDim2.new(1, 0, 1, -20),
				}, tile)
				Panel.createLabel({
					Text = app.Name,
					TextSize = 15,
					Size = UDim2.new(1, 0, 0, 20),
					Position = UDim2.new(0, 0, 1, -24),
				}, tile)
				tile.Activated:Connect(function()
					if app.OnPressed then
						app.OnPressed()
					else
						openApp = app
						newRender()
						focusFirst(page)
					end
				end)
			end
			return
		end
		local selected = GuiService.SelectedObject
		local selectedName = selected and selected:IsDescendantOf(page) and selected.Name
		local scrolled = page.CanvasPosition
		page:ClearAllChildren()
		Panel.create("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, page)
		if SHOWN.Render then
			SHOWN.Render(page)
		end
		page.CanvasPosition = scrolled
		if selectedName then
			GuiService.SelectedObject = page:FindFirstChild(selectedName) :: GuiObject?
		end
	end
	backButton.Activated:Connect(function()
		openApp = nil
		page.CanvasPosition = Vector2.zero
		newRender()
		focusFirst(home)
	end)
	panel, render = newPanel, newRender
	newRender()
	while true do
		task.wait(CLOCK_SECONDS)
		if newPanel:IsOpen() and not openApp then
			title.Text = getClockText()
		end
	end
end

function Module:Init()
	task.spawn(buildAsync)
end

return Module

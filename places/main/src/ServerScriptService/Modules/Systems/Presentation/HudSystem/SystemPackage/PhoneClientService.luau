--!strict

--[[
	The player's phone: a home screen of apps. An app either runs something, such as
	opening the map, or fills a page inside the phone.
]]

const GuiService = game:GetService("GuiService")
const Lighting = game:GetService("Lighting")

const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const PANEL_SIZE = Vector2.new(560, 364)
const TILE_SIZE = 96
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

local function buildAsync()
	local newPanel = Panel.newAsync("Phone", PANEL_SIZE)
	local root = newPanel.Root
	local backButton = Panel.createButton("< Back", UDim2.fromOffset(90, 44), root)
	backButton.Position = UDim2.fromOffset(12, 8)
	backButton.BackgroundColor3 = Panel.TileColor
	local title = Panel.createLabel({
		Position = UDim2.fromOffset(112, 8),
		Size = UDim2.new(1, -224, 0, 44),
		TextSize = 20,
	}, root)
	local function createPage(): ScrollingFrame
		return Panel.createList(UDim2.fromOffset(12, 62), UDim2.new(1, -24, 1, -74), root)
	end
	local home = createPage()
	Panel.create("UIGridLayout", {
		CellSize = UDim2.fromOffset(TILE_SIZE, TILE_SIZE),
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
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
				tile.BackgroundColor3 = Panel.TileColor
				Panel.createLabel({
					Text = app.Icon,
					TextSize = 40,
					Size = UDim2.new(1, 0, 1, -24),
				}, tile)
				Panel.createLabel({
					Text = app.Name,
					Size = UDim2.new(1, 0, 0, 22),
					Position = UDim2.new(0, 0, 1, -28),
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

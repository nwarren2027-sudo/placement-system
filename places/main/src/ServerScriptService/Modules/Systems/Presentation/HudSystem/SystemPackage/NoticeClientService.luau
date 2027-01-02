--!strict

--[[
	Short messages to the player. New ones push older ones up, and the last few stay
	readable on the phone.
]]

const Players = game:GetService("Players")

const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const MAX_SHOWN = 3
const MAX_RECENT = 20
const MAX_WIDTH = 420
const EDGE = 8
const WORDS_PER_SECOND = 3.5
const WATCH_SECONDS = 0.2

export type Notice = { Text: string, Time: number }

local Module = {}

Module.ShowSeconds = 6

local stack = nil :: Frame?
local neighbors = {} :: { GuiObject }
local shown = {} :: { { Label: TextLabel, EndsAt: number } }
local recent = {} :: { Notice }
local listeners = {} :: { () -> () }

-- Newest last.
function Module:GetRecent(): { Notice }
	return recent
end

function Module:ObserveChanged(listener: () -> ())
	table.insert(listeners, listener)
end

-- Keeps messages below something at the top of the screen, on screens too narrow for both.
function Module:KeepBelow(object: GuiObject)
	table.insert(neighbors, object)
end

local function getTop(frame: Frame): number
	local left = frame.AbsolutePosition.X + (frame.AbsoluteSize.X - MAX_WIDTH) / 2
	local top = EDGE
	for _, neighbor in neighbors do
		local right = neighbor.AbsolutePosition.X + neighbor.AbsoluteSize.X
		if neighbor.Visible and right > left then
			top = math.max(top, EDGE * 2 + neighbor.AbsoluteSize.Y)
		end
	end
	return top
end

local function removeShown(index: number)
	shown[index].Label:Destroy()
	table.remove(shown, index)
end

function Module:Show(text: string)
	table.insert(recent, { Text = text, Time = os.time() })
	if #recent > MAX_RECENT then
		table.remove(recent, 1)
	end
	for _, listener in listeners do
		listener()
	end
	for index, notice in shown do
		if notice.Label.Text == text then
			removeShown(index)
			break
		end
	end
	if #shown == MAX_SHOWN then
		removeShown(1)
	end
	local _, spaces = string.gsub(text, "%s+", "")
	local seconds = math.max(Module.ShowSeconds, (spaces + 1) / WORDS_PER_SECOND + 1)
	local label = Panel.createLabel({
		Text = text,
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = Panel.PanelColor,
		BackgroundTransparency = 0.05,
		TextSize = 18,
		LayoutOrder = #recent + os.time(),
	}, stack :: Frame)
	Panel.create("UISizeConstraint", { MaxSize = Vector2.new(MAX_WIDTH, math.huge) }, label)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, label)
	Panel.create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = Panel.BorderColor,
	}, label)
	Panel.create("UIPadding", {
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 18),
		PaddingRight = UDim.new(0, 14),
	}, label)
	-- Back over the padding, to the label's left edge.
	Panel.create("Frame", {
		Position = UDim2.fromOffset(-18, -8),
		Size = UDim2.new(0, 5, 1, 16),
		BackgroundColor3 = Panel.AccentColor,
		BorderSizePixel = 0,
	}, label)
	table.insert(shown, { Label = label, EndsAt = os.clock() + seconds })
end

-- An open screen has its tabs at the top, so messages move below it, one at a time.
local function arrange(frame: Frame, list: UIListLayout)
	local isPanelOpen = Panel.isAnyOpen()
	local top = getTop(frame)
	frame.Position = UDim2.fromOffset(0, top)
	frame.Size = UDim2.new(1, 0, 1, -top - EDGE)
	list.VerticalAlignment = if isPanelOpen
		then Enum.VerticalAlignment.Bottom
		else Enum.VerticalAlignment.Top
	for index, notice in shown do
		notice.Label.Visible = not isPanelOpen or index == #shown
	end
end

function Module:Init()
	local newGui = Panel.create("ScreenGui", {
		Name = "Notices",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		-- In front of open screens, since most messages answer a press on one.
		DisplayOrder = 10,
	})
	local frame = Panel.create("Frame", {
		BackgroundTransparency = 1,
	}, newGui)
	stack = frame
	local list = Panel.create("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, frame)
	task.spawn(function()
		newGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		while true do
			for index = #shown, 1, -1 do
				if os.clock() >= shown[index].EndsAt then
					removeShown(index)
				end
			end
			arrange(frame, list)
			task.wait(WATCH_SECONDS)
		end
	end)
end

return Module

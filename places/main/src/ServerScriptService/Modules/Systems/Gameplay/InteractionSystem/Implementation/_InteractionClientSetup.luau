--!strict

const Players = game:GetService("Players")
const ProximityPromptService = game:GetService("ProximityPromptService")

const InteractionClientService = require("../SystemPackage/InteractionClientService")
const NoticeClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NoticeClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const PROMPT_SIZE = Vector2.new(190, 52)
const KEY_NAMES = { ButtonX = "X" } :: { [string]: string? }

local Module = {}

local function showPrompt(
	prompt: ProximityPrompt,
	inputType: Enum.ProximityPromptInputType,
	parent: Instance
)
	local gui = Panel.create("BillboardGui", {
		Name = "Prompt",
		Adornee = prompt.Parent,
		Active = true,
		AlwaysOnTop = true,
		ResetOnSpawn = false,
		LightInfluence = 0,
		Size = UDim2.fromOffset(PROMPT_SIZE.X, PROMPT_SIZE.Y),
	})
	-- A button, so that a tap or a click on it works as well as the key.
	local button = Panel.createButton("", UDim2.fromScale(1, 1), gui)
	button.BackgroundColor3 = Panel.PanelColor
	button.BackgroundTransparency = 0.08
	button.Selectable = false
	local stroke = button:FindFirstChildOfClass("UIStroke") :: UIStroke
	stroke.Color = Panel.AccentColor
	stroke.Thickness = 1.5
	local isTouch = inputType == Enum.ProximityPromptInputType.Touch
	local key = if inputType == Enum.ProximityPromptInputType.Gamepad
		then prompt.GamepadKeyCode.Name
		else prompt.KeyboardKeyCode.Name
	local keyLabel = Panel.createLabel({
		Text = if isTouch then "👆" else KEY_NAMES[key] or key,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 9, 0.5, 0),
		Size = UDim2.fromOffset(34, 34),
		BackgroundTransparency = if isTouch then 1 else 0,
		BackgroundColor3 = Panel.AccentColor,
		TextColor3 = Panel.PanelColor,
		TextSize = 22,
		Font = Panel.BoldFont,
	}, button)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, keyLabel)
	local function createText(y: number, height: number, properties: { [string]: any }): TextLabel
		local label = Panel.createLabel(properties, button)
		label.Position = UDim2.fromOffset(52, y)
		label.Size = UDim2.new(1, -60, 0, height)
		label.TextWrapped = false
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.TextXAlignment = Enum.TextXAlignment.Left
		return label
	end
	local actionLabel = createText(6, 22, { TextSize = 19, Font = Panel.BoldFont })
	local objectLabel = createText(27, 18, { TextSize = 15, TextColor3 = Panel.MutedColor })
	local function write()
		actionLabel.Text = prompt.ActionText
		objectLabel.Text = prompt.ObjectText
	end
	write()
	local changed = prompt.Changed:Connect(write)
	button.MouseButton1Down:Connect(function()
		prompt:InputHoldBegin()
	end)
	button.MouseButton1Up:Connect(function()
		prompt:InputHoldEnd()
	end)
	gui.Parent = parent
	prompt.PromptHidden:Once(function()
		changed:Disconnect()
		gui:Destroy()
	end)
end

function Module:Init()
	task.spawn(function()
		-- Buttons on a billboard only take clicks from inside PlayerGui.
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
			if prompt.Style == Enum.ProximityPromptStyle.Custom then
				showPrompt(prompt, inputType, playerGui)
			end
		end)
	end)
end

-- In Start, once NoticeClientService has made the place its messages go.
function Module:Start()
	InteractionClientService:ObserveNotice(function(message)
		NoticeClientService:Show(message)
	end)
end

return Module

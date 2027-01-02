--!strict

--[[
	Decorating: while it is on, the player picks up the furniture in their home, turns it,
	and puts it down. The server checks every spot again.
]]

const CollectionService = game:GetService("CollectionService")
const ContextActionService = game:GetService("ContextActionService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const RunService = game:GetService("RunService")
const UserInputService = game:GetService("UserInputService")

const DecorClientService = require("../SystemPackage/DecorClientService")
const DecorPanel = require("./DecorPanel")
const HudClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/HudClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PlacementRules = require("../SystemPackage/PlacementRules")

type Held = {
	Kind: string,
	Mount: PlacementRules.Mount,
	Shape: PlacementRules.Shape,
	Ghost: Model,
	Outline: Highlight,
	-- The piece being moved, or nil for a new one.
	Original: Model?,
	Turn: number,
	-- Where it would go, and why it can't.
	Frame: CFrame?,
	Problem: string?,
}

const OPEN_ACTION, TURN_ACTION = "DecorOpen", "DecorTurn"
const USE_ACTION, AWAY_ACTION, BACK_ACTION = "DecorUse", "DecorPutAway", "DecorBack"
const AIM_STEP = "DecorAim"
const PRIORITY = Enum.ContextActionPriority.High.Value
const TURN_STEP = 45
-- Studs between the spots that furniture on the floor snaps to.
const GRID = 0.25
const REACH = 150
const NUDGES = { 0.25, 0.5, 1, 1.75, 2.5 }
const BAR_SIZE = Vector2.new(520, 84)

local Module = {}

local isDecorating = false
local held = nil :: Held?
local hovered = nil :: Model?
local lastTap = nil :: Vector2?
local hoverOutline: Highlight
local panel = nil :: DecorPanel.DecorPanel?
local hint: TextLabel
local buttons = {} :: { [string]: TextButton }

local function isTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- The ray under the mouse, the last tap, or the middle of the screen for a controller.
local function getAim(): Ray
	local camera = workspace.CurrentCamera :: Camera
	local point = camera.ViewportSize / 2
	if isTouch() then
		point = lastTap or point
	elseif UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
		point = UserInputService:GetMouseLocation()
	end
	return camera:ViewportPointToRay(point.X, point.Y)
end

local function setHidden(model: Model?, isHidden: boolean)
	if not model then
		return
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if isHidden then 1 else 0
		end
	end
end

local function drop()
	if held then
		held.Ghost:Destroy()
		setHidden(held.Original, false)
		held = nil
	end
end

local function hold(kind: string, source: Model, original: Model?, turn: number)
	drop()
	local ghost = source:Clone()
	ghost:SetAttribute("PieceId", nil)
	CollectionService:RemoveTag(ghost, "Interactable")
	for _, part in ghost:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
		elseif part:IsA("ProximityPrompt") then
			part:Destroy()
		end
	end
	local outline = Panel.create("Highlight", { FillTransparency = 0.6 }, ghost)
	setHidden(original, true)
	ghost.Parent = workspace
	lastTap = nil
	held = {
		Kind = kind,
		Mount = PlacementRules.getMount(source) or "Floor",
		Shape = PlacementRules.getShape(source),
		Ghost = ghost,
		Outline = outline,
		Original = original,
		Turn = turn,
	}
end

-- Starts putting in a new one, with its front to the player.
local function holdNew(kind: string)
	local folder = ReplicatedStorage:FindFirstChild("Furniture")
	local source = folder and folder:FindFirstChild(kind) :: Model?
	local camera = workspace.CurrentCamera
	if not source or not camera then
		return
	end
	local _, yaw = camera.CFrame:ToOrientation()
	hold(kind, source, nil, math.round((math.deg(yaw) + 180) / TURN_STEP) * TURN_STEP % 360)
end

local function pickUp(piece: Model)
	local home = DecorClientService:GetHome()
	local kind = piece:GetAttribute("Furniture")
	if home and typeof(kind) == "string" then
		local _, yaw = home:GetPivot():ToObjectSpace(piece:GetPivot()):ToOrientation()
		hold(kind, piece, piece, math.round(math.deg(yaw)) % 360)
	end
end

-- Where the player is pointing that could hold the piece, before checking if it fits.
local function findSpot(item: Held, home: Model): CFrame?
	local aim = getAim()
	local function isHome(part: BasePart): boolean
		return part:IsDescendantOf(home)
	end
	local function isSurface(name: string): (BasePart) -> boolean
		return function(part)
			return isHome(part) and part:GetAttribute("Surface") == name
		end
	end
	local pivot = home:GetPivot()
	local direction = aim.Direction * REACH
	if item.Mount == "Wall" then
		local hit = PlacementRules.cast(aim.Origin, direction, item.Original, isSurface("Wall"))
		if not hit or math.abs(hit.Normal.Y) > 0.1 then
			return nil
		end
		local middle = item.Shape.Center.Position.Y
		local position = hit.Position + hit.Normal * item.Shape.Size.Z / 2 - Vector3.yAxis * middle
		return CFrame.lookAlong(position, hit.Normal)
	end
	local turn = CFrame.Angles(0, math.rad(item.Turn), 0)
	if item.Mount == "Surface" then
		local hit = PlacementRules.cast(aim.Origin, direction, item.Original, isHome)
		return if hit then CFrame.new(hit.Position) * pivot.Rotation * turn else nil
	end
	local hit = PlacementRules.cast(aim.Origin, direction, item.Original, isSurface("Floor"))
	if not hit then
		return nil
	end
	local own = pivot:PointToObjectSpace(hit.Position)
	local snapped =
		Vector3.new(math.round(own.X / GRID) * GRID, own.Y, math.round(own.Z / GRID) * GRID)
	return pivot * CFrame.new(snapped) * turn
end

-- Checks the spot, or else the nearest ones around it, so that furniture slides up to walls.
local function findFit(item: Held, home: Model, spot: CFrame): (CFrame?, string?)
	local frame, problem = PlacementRules.resolve(home, item.Mount, item.Shape, spot, item.Original)
	if frame then
		return frame, problem
	end
	for _, distance in NUDGES do
		for turn = 0, 315, 45 do
			local angle = math.rad(turn)
			-- Pictures slide along their wall, and the rest along the floor.
			local offset = if item.Mount == "Wall"
				then spot.Rotation * Vector3.new(math.cos(angle), math.sin(angle), 0)
				else Vector3.new(math.cos(angle), 0, math.sin(angle))
			local nudged = PlacementRules.resolve(
				home,
				item.Mount,
				item.Shape,
				spot + offset * distance,
				item.Original
			)
			if nudged then
				return nudged, nil
			end
		end
	end
	return nil, problem
end

local function getHint(): string
	if Panel.isAnyOpen() then
		return ""
	end
	if held then
		return if held.Problem then held.Problem elseif isTouch() then "Tap where it goes" else ""
	end
	if isTouch() then
		return "Tap something to move it"
	end
	return if hovered then "Click to move it" else "Point at something to move it"
end

local function aim()
	local home = DecorClientService:GetHome()
	if not home then
		return
	end
	local item = held
	if item then
		local spot = findSpot(item, home)
		if spot then
			local frame, problem = findFit(item, home, spot)
			item.Frame, item.Problem = frame, problem
			item.Ghost:PivotTo(frame or spot)
		end
		item.Outline.FillColor = if item.Frame then Panel.AccentColor else Panel.DangerColor
		item.Outline.OutlineColor = item.Outline.FillColor
		hovered = nil
	elseif not isTouch() and not Panel.isAnyOpen() then
		local ray = getAim()
		local hit = PlacementRules.cast(ray.Origin, ray.Direction * REACH, nil, function(part)
			return part:IsDescendantOf(home)
		end)
		hovered = hit and PlacementRules.findPiece(hit.Instance)
	else
		hovered = nil
	end
	hoverOutline.Adornee = hovered
	hoverOutline.Enabled = hovered ~= nil
	hint.Text = getHint()
end

local function updateBar()
	local isHome = DecorClientService:GetState() ~= nil
	local isKeyboard = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	local function show(name: string, text: string, key: string, isShown: boolean)
		buttons[name].Visible = isShown and isHome
		buttons[name].Text = if isKeyboard and key ~= "" then `{text} [{key}]` else text
	end
	local isHolding = held ~= nil
	show("Decorate", "🛋 Decorate", "H", not isDecorating)
	show("Add", "＋ Add", "H", isDecorating and not isHolding)
	show("Colors", "🎨 Colors", "", isDecorating and not isHolding)
	show("Done", "Done", "G", isDecorating and not isHolding)
	show("Place", "Place", "", isHolding)
	show("Turn", "🔄 Turn", "R", held ~= nil and held.Mount ~= "Wall")
	show("PutAway", "📦 Put away", "X", held ~= nil and held.Original ~= nil)
	show("Cancel", "Cancel", "G", isHolding)
	hint.Visible = isDecorating and isHome
end

local function place()
	local home, item = DecorClientService:GetHome(), held
	local frame = item and item.Frame
	if not home or not item or not frame then
		return
	end
	local own = home:GetPivot():ToObjectSpace(frame)
	local _, yaw = own:ToOrientation()
	local id = item.Original and item.Original:GetAttribute("PieceId")
	if typeof(id) == "string" then
		DecorClientService:Move(id, own.Position, math.deg(yaw))
	else
		DecorClientService:Place(item.Kind, own.Position, math.deg(yaw))
	end
	drop()
	updateBar()
end

local function turnHeld()
	if held then
		held.Turn = (held.Turn + TURN_STEP) % 360
	end
end

local function putAway()
	local id = held and held.Original and held.Original:GetAttribute("PieceId")
	if typeof(id) == "string" then
		DecorClientService:PutAway(id)
		drop()
		updateBar()
	end
end

local function pickUpAtAim()
	local home = DecorClientService:GetHome()
	local ray = getAim()
	local hit = home
		and PlacementRules.cast(ray.Origin, ray.Direction * REACH, nil, function(part)
			return part:IsDescendantOf(home)
		end)
	local piece = hit and PlacementRules.findPiece(hit.Instance)
	if piece then
		pickUp(piece)
		updateBar()
	end
end

local stop: () -> ()

local function goBack()
	if held then
		drop()
		updateBar()
	else
		stop()
	end
end

-- Runs the function when a key goes down, unless a screen is open.
local function bind(action: string, run: () -> (), ...: Enum.KeyCode)
	ContextActionService:BindActionAtPriority(action, function(_, state)
		if Panel.isAnyOpen() then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			run()
		end
		return Enum.ContextActionResult.Sink
	end, false, PRIORITY, ...)
end

local function start()
	isDecorating = true
	bind(TURN_ACTION, turnHeld, Enum.KeyCode.R, Enum.KeyCode.ButtonL1)
	bind(AWAY_ACTION, putAway, Enum.KeyCode.X, Enum.KeyCode.ButtonY)
	bind(BACK_ACTION, goBack, Enum.KeyCode.G, Enum.KeyCode.ButtonB)
	bind(USE_ACTION, function()
		if held then
			place()
		else
			pickUpAtAim()
		end
	end, Enum.KeyCode.ButtonR2)
	RunService:BindToRenderStep(AIM_STEP, Enum.RenderPriority.Camera.Value + 1, aim)
	updateBar()
end

stop = function()
	if not isDecorating then
		return
	end
	isDecorating = false
	drop()
	hoverOutline.Enabled = false
	RunService:UnbindFromRenderStep(AIM_STEP)
	for _, action in { TURN_ACTION, AWAY_ACTION, BACK_ACTION, USE_ACTION } do
		ContextActionService:UnbindAction(action)
	end
	updateBar()
end

local function openOrAdd()
	if not isDecorating then
		start()
	elseif panel and not held then
		panel.Open("Furniture")
	end
end

local function buildBar()
	local bar = HudClientService:CreateCluster(
		"DecorBar",
		Vector2.new(0.5, 1),
		BAR_SIZE,
		-- Above the notices.
		Vector2.new(0, -44)
	)
	hint = Panel.createLabel({
		Size = UDim2.new(1, 0, 0, 28),
		TextSize = 18,
		Font = Panel.BoldFont,
		TextStrokeTransparency = 0.4,
		Visible = false,
	}, bar)
	local row = Panel.create("Frame", {
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundTransparency = 1,
	}, bar)
	Panel.create("UIListLayout", {
		Padding = UDim.new(0, 8),
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)
	local function add(name: string, width: number, color: Color3, onPressed: () -> ())
		local button = Panel.createButton("", UDim2.fromOffset(width, 48), row)
		button.Name = name
		button.LayoutOrder = #row:GetChildren()
		button.BackgroundColor3 = color
		button.Visible = false
		button.Activated:Connect(onPressed)
		buttons[name] = button
	end
	add("Decorate", 160, Panel.PanelColor, openOrAdd)
	add("Add", 116, Panel.AccentColor, openOrAdd)
	add("Colors", 124, Panel.PanelColor, function()
		if panel then
			panel.Open("Colors")
		end
	end)
	add("Done", 124, Panel.PanelColor, function()
		stop()
	end)
	add("Place", 110, Panel.AccentColor, place)
	add("Turn", 110, Panel.PanelColor, turnHeld)
	add("PutAway", 148, Panel.PanelColor, putAway)
	add("Cancel", 116, Panel.PanelColor, goBack)
end

function Module:Init()
	hoverOutline = Panel.create("Highlight", {
		Name = "DecorHover",
		FillTransparency = 0.8,
		FillColor = Panel.AccentColor,
		OutlineColor = Panel.AccentColor,
		Enabled = false,
	}, workspace)
	buildBar()
	task.spawn(function()
		panel = DecorPanel.newAsync(function(kind)
			if not isDecorating then
				start()
			end
			holdNew(kind)
			updateBar()
		end)
	end)
	DecorClientService:ObserveChanged(function()
		if DecorClientService:GetState() then
			bind(OPEN_ACTION, openOrAdd, Enum.KeyCode.H, Enum.KeyCode.DPadLeft)
		else
			ContextActionService:UnbindAction(OPEN_ACTION)
			stop()
		end
		updateBar()
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateBar)
	UserInputService.InputBegan:Connect(function(input, isProcessed)
		local isClick = input.UserInputType == Enum.UserInputType.MouseButton1
		if not isClick or isProcessed or not isDecorating or Panel.isAnyOpen() then
			return
		end
		if held then
			place()
		else
			pickUpAtAim()
		end
	end)
	UserInputService.TouchTapInWorld:Connect(function(position, isProcessed)
		if isProcessed or not isDecorating then
			return
		end
		lastTap = position
		if not held then
			pickUpAtAim()
		end
	end)
end

return Module

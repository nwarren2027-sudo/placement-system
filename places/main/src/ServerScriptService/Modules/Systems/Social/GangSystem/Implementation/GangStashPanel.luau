--!strict

-- The screen for a gang's stash. Things move on it first, and for real with Save.

const GangClientService = require("../SystemPackage/GangClientService")
const GangRules = require("../SystemPackage/GangRules")
const InventoryClientService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/SystemPackage/InventoryClientService"
)
const ItemCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemCatalog"
)
const ItemModels = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemModels"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const PANEL_SIZE = Vector2.new(660, 400)
const MARGIN, TOP = 12, 66
const CARD_WIDTH, CARD_HEIGHT = 312, 256
const ROW_HEIGHT = 50
const LEFT = Enum.TextXAlignment.Left

type Side = { Title: TextLabel, List: ScrollingFrame, Sign: number }

local Module = {}

function Module.buildAsync()
	local panel = Panel.newAsync("GangStash", PANEL_SIZE)
	local root = panel.Root
	Panel.createLabel({
		Text = "📦  Gang stash",
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.fromOffset(500, 44),
		TextSize = 22,
		Font = Panel.BoldFont,
		TextXAlignment = LEFT,
	}, root)
	-- Above zero goes into the stash.
	local moved = {} :: { [string]: number }

	-- Sign is which way this side's buttons move things.
	local function createSide(x: number, sign: number): Side
		local card = Panel.createCard({
			Position = UDim2.fromOffset(x, TOP),
			Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT),
		}, root)
		local title = Panel.createLabel({
			Position = UDim2.fromOffset(12, 6),
			Size = UDim2.new(1, -24, 0, 26),
			TextSize = 18,
			Font = Panel.BoldFont,
			TextXAlignment = LEFT,
		}, card)
		local list = Panel.createList(UDim2.fromOffset(8, 38), UDim2.new(1, -12, 1, -46), card)
		Panel.create("UIListLayout", {
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.Name,
		}, list)
		return { Title = title, List = list, Sign = sign }
	end
	local bag = createSide(MARGIN, 1)
	local stash = createSide(MARGIN * 2 + CARD_WIDTH, -1)
	local undoButton = Panel.createButton("Undo", UDim2.fromOffset(200, 50), root)
	undoButton.Position = UDim2.fromOffset(MARGIN, TOP + CARD_HEIGHT + 14)
	undoButton.BackgroundColor3 = Panel.TileColor
	local saveButton = Panel.createButton("Save", UDim2.fromOffset(426, 50), root)
	saveButton.Position = UDim2.fromOffset(MARGIN + 210, TOP + CARD_HEIGHT + 14)

	local render: () -> ()

	local function move(id: string, change: number)
		local sum = (moved[id] or 0) + change
		moved[id] = (if sum ~= 0 then sum else nil) :: any
		render()
	end

	local function addRow(side: Side, id: string, amount: number)
		local item = ItemCatalog.Items[id]
		if not item then
			return
		end
		local row = Panel.createCard({
			Name = item.Name,
			Size = UDim2.new(1, -10, 0, ROW_HEIGHT),
			BackgroundColor3 = Panel.PanelColor,
		}, side.List)
		ItemModels.createView(id, UDim2.fromOffset(ROW_HEIGHT, ROW_HEIGHT), row)
		local isStuck = side.Sign > 0 and item.IsContraband
		for line, text in { item.Name, if isStuck then "Too risky to leave" else `x{amount}` } do
			Panel.createLabel({
				Text = text,
				Position = UDim2.fromOffset(54, if line == 1 then 5 else 25),
				Size = UDim2.new(1, if isStuck then -58 else -166, 0, 20),
				TextSize = if line == 1 then 16 else 14,
				TextColor3 = if line == 1 then Panel.TextColor else Panel.MutedColor,
				TextWrapped = false,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextXAlignment = LEFT,
			}, row)
		end
		if isStuck then
			return
		end
		for index, count in { 1, amount } do
			local button =
				Panel.createButton(if index == 1 then "1" else "All", UDim2.fromOffset(50, 44), row)
			button.Position = UDim2.new(1, -3 - (3 - index) * 52, 0, 3)
			button.BackgroundColor3 = Panel.TileColor
			button.Activated:Connect(function()
				move(id, side.Sign * count)
			end)
		end
	end

	local function fill(side: Side, items: { [string]: number }): number
		local scroll, total = side.List.CanvasPosition, 0
		for _, child in side.List:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local ids = table.clone(items)
		for id in moved do
			ids[id] = ids[id] or 0
		end
		for id, held in ids do
			local amount = held - side.Sign * (moved[id] or 0)
			if amount > 0 then
				total += amount
				addRow(side, id, amount)
			end
		end
		side.List.CanvasPosition = scroll
		return total
	end

	function render()
		local gang = GangClientService:GetView().Gang
		if not gang then
			panel:Close()
			return
		end
		fill(bag, InventoryClientService:GetInventory().Items :: { [string]: number })
		local total = fill(stash, gang.Stash or {})
		local size = GangRules.getStashSize(gang)
		bag.Title.Text = "Your bag"
		stash.Title.Text = `Stash {total}/{size}`
		stash.Title.TextColor3 = if total > size then Panel.DangerColor else Panel.TextColor
		local hasMoves = next(moved) ~= nil
		undoButton.Visible = hasMoves
		saveButton.BackgroundColor3 = if hasMoves and total <= size
			then Panel.AccentColor
			else Panel.OffColor
		saveButton.Text = if total > size then "Too many items" else "Save"
	end

	undoButton.Activated:Connect(function()
		table.clear(moved)
		render()
	end)
	saveButton.Activated:Connect(function()
		if next(moved) ~= nil and saveButton.BackgroundColor3 == Panel.AccentColor then
			GangClientService:Request("MoveItems", table.clone(moved))
			table.clear(moved)
			render()
		end
	end)
	local function refresh()
		if panel:IsOpen() then
			render()
		end
	end
	GangClientService:ObserveChanged(refresh)
	InventoryClientService:ObserveChanged(refresh)
	GangClientService:ObserveOpened(function(page, position, distance)
		if page == "Stash" then
			table.clear(moved)
			panel:Open(saveButton, { Position = position, Distance = distance })
			render()
		end
	end)
end

return Module

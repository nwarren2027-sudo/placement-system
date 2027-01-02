--!strict

const GuiService = game:GetService("GuiService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")

const CosmeticCatalog = require("./CosmeticCatalog")
const CosmeticClientService = require("../SystemPackage/CosmeticClientService")
const CosmeticTypes = require("../SystemPackage/CosmeticTypes")
const LookView = require("./LookView")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PhoneClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/PhoneClientService"
)
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const PANEL_SIZE = Vector2.new(672, 400)
const VIEW_WIDTH = 204
const RIGHT_X = 228
const RIGHT_WIDTH = PANEL_SIZE.X - RIGHT_X - 12
const TOP, TAB_HEIGHT, GAP = 66, 44, 6
const TILE = Vector2.new(100, 100)
const LEFT = Enum.TextXAlignment.Left

local Module = {}

local function countLook(look: CosmeticTypes.Look): number
	local count = 0
	for _ in look do
		count += 1
	end
	return count
end

local function isSameLook(first: CosmeticTypes.Look, second: CosmeticTypes.Look): boolean
	for slot, id in first do
		if second[slot] ~= id then
			return false
		end
	end
	return countLook(first) == countLook(second)
end

local function addPicture(id: string, cosmetic: CosmeticCatalog.Cosmetic, tile: GuiObject)
	local position, size = UDim2.fromOffset(18, 6), UDim2.fromOffset(64, 64)
	local asset = cosmetic.Assets[1]
	if asset then
		Panel.create("ImageLabel", {
			Image = `rbxthumb://type=Asset&id={asset.Id}&w=150&h=150`,
			ImageColor3 = cosmetic.Tint or Color3.new(1, 1, 1),
			Position = position,
			Size = size,
			BackgroundTransparency = 1,
		}, tile)
		return
	end
	local props = ReplicatedStorage:FindFirstChild("CosmeticProps")
	local prop = props and props:FindFirstChild(id) :: Model?
	if not prop then
		return
	end
	local view = Panel.create("ViewportFrame", {
		Position = position,
		Size = size,
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(190, 190, 190),
	}, tile)
	local model = prop:Clone()
	model.Parent = view
	local middle, extents = model:GetBoundingBox()
	local from = Vector3.new(0.5, 0.35, -1).Unit * extents.Magnitude * 1.9
	view.CurrentCamera = Panel.create("Camera", {
		FieldOfView = 30,
		CFrame = CFrame.lookAt(middle.Position + from, middle.Position),
	}, view)
end

local function buildAsync()
	local panel = Panel.newAsync("Wardrobe", PANEL_SIZE)
	local root = panel.Root
	local title = Panel.createLabel({
		Position = UDim2.fromOffset(16, 5),
		Size = UDim2.fromOffset(560, 26),
		TextSize = 22,
		Font = Panel.BoldFont,
		TextXAlignment = LEFT,
	}, root)
	local subtitle = Panel.createLabel({
		Position = UDim2.fromOffset(16, 30),
		Size = UDim2.fromOffset(560, 20),
		TextSize = 15,
		TextColor3 = Panel.MutedColor,
		TextXAlignment = LEFT,
	}, root)
	local viewHeight = PANEL_SIZE.Y - TOP - 12
	local lookView =
		LookView.create(UDim2.fromOffset(12, TOP), UDim2.fromOffset(VIEW_WIDTH, viewHeight), root)
	local nameLabel = Panel.createLabel({
		Position = UDim2.fromOffset(18, TOP + 6),
		Size = UDim2.fromOffset(VIEW_WIDTH - 12, 40),
		Font = Panel.BoldFont,
		TextStrokeTransparency = 0.4,
	}, root)
	local content = Panel.create("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(RIGHT_X, TOP),
		Size = UDim2.fromOffset(RIGHT_WIDTH, viewHeight),
		BackgroundTransparency = 1,
	}, root) :: Frame

	-- Nil while the player looks through their own things.
	local goods = nil :: CosmeticClientService.Goods?
	local tab = CosmeticCatalog.Tabs[1]
	local isOnOutfits = false
	-- What the preview wears, including things they don't own yet.
	local tried = {} :: CosmeticTypes.Look
	local chosen = nil :: string?
	local drawnTab = ""
	local render: () -> ()

	local function getOwned(look: CosmeticTypes.Look): CosmeticTypes.Look
		local owned = CosmeticClientService:GetWardrobe().Owned
		local result = {} :: CosmeticTypes.Look
		for slot, id in look do
			if owned[id] then
				result[slot] = id
			end
		end
		return result
	end

	local function setTried(look: CosmeticTypes.Look)
		tried = look
		lookView.Show(tried)
	end

	local function addBottomButton(text: string, name: string, x: number, width: number): TextButton
		local button = Panel.createButton(text, UDim2.fromOffset(width, 50), content)
		button.Name = name
		button.Position = UDim2.fromOffset(x, viewHeight - 50)
		return button
	end

	local function addTile(
		list: Instance,
		id: string,
		cosmetic: CosmeticCatalog.Cosmetic,
		price: number?
	)
		local isOn = tried[cosmetic.Slot] == id
		local tile = Panel.createButton("", UDim2.fromOffset(TILE.X, TILE.Y), list)
		tile.Name = id
		tile.LayoutOrder = cosmetic.Order
		tile.BackgroundColor3 = if isOn then Panel.SelectedColor else Panel.TileColor
		addPicture(id, cosmetic, tile)
		Panel.createLabel({
			Text = if price then formatMoney(price) else "Yours",
			Position = UDim2.fromOffset(4, 74),
			Size = UDim2.new(1, -8, 0, 20),
			TextColor3 = if price then Panel.MoneyColor else Panel.AccentColor,
			Font = Panel.BoldFont,
		}, tile)
		tile.Activated:Connect(function()
			local look = table.clone(tried) :: { [string]: string? }
			look[cosmetic.Slot] = if isOn then nil else id
			chosen = if isOn then nil else id
			setTried(look :: CosmeticTypes.Look)
			render()
		end)
	end

	local function renderOutfits()
		local list = Panel.createList(
			UDim2.fromOffset(0, 0),
			UDim2.fromOffset(RIGHT_WIDTH, viewHeight - 58),
			content
		)
		Panel.create("UIListLayout", {
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, list)
		local outfits = CosmeticClientService:GetWardrobe().Outfits or {}
		for index = 1, CosmeticTypes.MaxOutfits do
			local outfit = outfits[tostring(index)]
			local count = if outfit then countLook(outfit) else 0
			local options: { Panel.Option } = {
				{
					Text = "Save",
					IsQuiet = true,
					OnPressed = function()
						CosmeticClientService:Request("SaveOutfit", index, getOwned(tried))
					end,
				},
			}
			if outfit then
				table.insert(options, {
					Text = "Wear",
					OnPressed = function()
						chosen = nil
						setTried(table.clone(outfit))
						CosmeticClientService:Request("WearOutfit", index)
					end,
				})
			end
			Panel.createRow(
				list,
				index,
				`Outfit {index}`,
				if not outfit
					then "Empty"
					elseif count == 0 then "Your own avatar"
					elseif count == 1 then "1 thing"
					else `{count} things`,
				options
			)
		end
		local back = addBottomButton("Back", "Outfits", 0, RIGHT_WIDTH)
		back.BackgroundColor3 = Panel.TileColor
		back.Activated:Connect(function()
			isOnOutfits = false
			render()
		end)
	end

	-- The tabs with something in them.
	local function getTabs(): { string }
		local owned = CosmeticClientService:GetWardrobe().Owned
		local hasItems = {} :: { [string]: boolean? }
		for id, cosmetic in CosmeticCatalog.Cosmetics :: { [string]: CosmeticCatalog.Cosmetic } do
			if if goods then goods[id] ~= nil else owned[id] then
				hasItems[cosmetic.Tab] = true
			end
		end
		local tabs = {}
		for _, name in CosmeticCatalog.Tabs do
			if hasItems[name] then
				table.insert(tabs, name)
			end
		end
		return tabs
	end

	local function renderItems()
		local wardrobe = CosmeticClientService:GetWardrobe()
		local width = (RIGHT_WIDTH - GAP * (#CosmeticCatalog.Tabs - 1)) / #CosmeticCatalog.Tabs
		for index, name in getTabs() do
			local button = Panel.createButton(name, UDim2.fromOffset(width, TAB_HEIGHT), content)
			button.Name = `Tab{name}`
			button.Position = UDim2.fromOffset((index - 1) * (width + GAP), 0)
			button.TextSize = 16
			button.BackgroundColor3 = if name == tab then Panel.AccentColor else Panel.TileColor
			button.Activated:Connect(function()
				tab = name
				render()
			end)
		end
		local list = Panel.createList(
			UDim2.fromOffset(0, TAB_HEIGHT + 8),
			UDim2.fromOffset(RIGHT_WIDTH, viewHeight - TAB_HEIGHT - 66),
			content
		)
		Panel.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(TILE.X, TILE.Y),
			CellPadding = UDim2.fromOffset(6, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, list)
		local count = 0
		for id, cosmetic in CosmeticCatalog.Cosmetics :: { [string]: CosmeticCatalog.Cosmetic } do
			local isOwned = wardrobe.Owned[id]
			local offered = goods and goods[id]
			if cosmetic.Tab == tab and (offered or not goods and isOwned) then
				count += 1
				addTile(list, id, cosmetic, if offered and not isOwned then offered.Price else nil)
			end
		end
		if count == 0 then
			Panel.createLabel({
				Text = "Nothing here yet. Clothing stores and barber shops sell things to wear.",
				Position = UDim2.fromOffset(20, TAB_HEIGHT + 40),
				Size = UDim2.fromOffset(RIGHT_WIDTH - 40, 60),
				TextColor3 = Panel.MutedColor,
			}, content)
		end

		local half = (RIGHT_WIDTH - 8) / 2
		local outfits = addBottomButton("👕  Outfits", "Outfits", 0, half)
		outfits.BackgroundColor3 = Panel.TileColor
		outfits.Activated:Connect(function()
			isOnOutfits = true
			render()
		end)
		local offered = if chosen
				and goods
				and not wardrobe.Owned[chosen]
			then goods[chosen]
			else nil
		local act = addBottomButton("", "Act", half + 8, half)
		if chosen and offered then
			local id, price = chosen, offered.Price
			local isSoldOut = offered.Left == 0
			act.Text = if isSoldOut then "Sold out" else `🛒  Buy  {formatMoney(price)}`
			act.BackgroundColor3 = if isSoldOut then Panel.OffColor else Panel.AccentColor
			act.Activated:Connect(function()
				if not isSoldOut then
					CosmeticClientService:Request("Buy", id, price)
				end
			end)
			return
		end
		local look = getOwned(tried)
		local isWorn = isSameLook(look, wardrobe.Equipped)
		act.Text = if isWorn then "✓  Wearing" else "Wear"
		act.BackgroundColor3 = if isWorn then Panel.OffColor else Panel.AccentColor
		act.Activated:Connect(function()
			if not isWorn then
				CosmeticClientService:Request("Wear", look)
			end
		end)
	end

	function render()
		local selected = GuiService.SelectedObject
		local selectedName = if selected and selected:IsDescendantOf(content)
			then selected.Name
			else nil
		local oldList = content:FindFirstChildOfClass("ScrollingFrame")
		local scroll = if oldList and drawnTab == tab then oldList.CanvasPosition else Vector2.zero
		content:ClearAllChildren()
		local cosmetic = chosen and CosmeticCatalog.Cosmetics[chosen]
		nameLabel.Text = if cosmetic then cosmetic.Name else ""
		if isOnOutfits then
			renderOutfits()
		else
			renderItems()
		end
		local newList = content:FindFirstChildOfClass("ScrollingFrame")
		if newList then
			newList.CanvasPosition = scroll
		end
		drawnTab = if isOnOutfits then "" else tab
		if selectedName then
			GuiService.SelectedObject = (
				content:FindFirstChild(selectedName, true) or content:FindFirstChild("Act")
			) :: GuiObject?
		end
	end

	local function open(
		name: string,
		detail: string,
		newGoods: CosmeticClientService.Goods?,
		near: { Position: Vector3, Distance: number }?
	)
		title.Text, subtitle.Text = name, detail
		goods, chosen, isOnOutfits = newGoods, nil, false
		tab = getTabs()[1] or tab
		setTried(table.clone(CosmeticClientService:GetWardrobe().Equipped))
		render()
		panel:Open(content:FindFirstChild("Act") :: GuiObject?, near)
	end

	CosmeticClientService:ObserveChanged(function()
		if panel:IsOpen() then
			render()
		end
	end)
	CosmeticClientService:ObserveOpened(function(store, offer, position, distance)
		if position and distance then
			open(
				if store == CosmeticCatalog.BarberStore then `💈  {store}` else `👕  {store}`,
				if offer.Seller then `Run by {offer.Seller}` else "Tap something to try it on",
				offer.Goods,
				{ Position = position, Distance = distance }
			)
		elseif goods and panel:IsOpen() then
			goods = offer.Goods
			render()
		end
	end)
	PhoneClientService:AddApp({
		Name = "Wardrobe",
		Icon = "👕",
		Order = 3.05,
		OnPressed = function()
			open("👕  Wardrobe", "Everything you own, over your own avatar", nil)
		end,
	})
end

function Module:Init()
	task.spawn(buildAsync)
end

return Module

--!strict

const GuiService = game:GetService("GuiService")
const Players = game:GetService("Players")

const BusinessCatalog = require("./BusinessCatalog")
const BusinessClientService = require("../SystemPackage/BusinessClientService")
const BusinessRules = require("../SystemPackage/BusinessRules")
const CurrencyClientService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyClientService"
)
const HomeView = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PropertySystem/Implementation/HomeView"
)
const MapData = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/Implementation/MapData"
)
const NavigationClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NavigationClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PhoneClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/PhoneClientService"
)
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const PANEL_SIZE = Vector2.new(700, 380)
const APP_NAME = "Business"
const MARGIN, GAP = 12, 8
const CARD_TOP, CARD_HEIGHT = 64, 58
const TAB_TOP, TAB_HEIGHT = 130, 44
const PAGE_TOP = 182
const TABS = {
	{ Name = "Stock", Icon = "📦" },
	{ Name = "Workers", Icon = "👥" },
	{ Name = "Records", Icon = "🧾" },
	{ Name = "Settings", Icon = "⚙" },
}
const UPGRADES = {
	{ Id = "Storage", Name = "Bigger storage", Detail = "Holds 50% more stock" },
	{ Id = "Customers", Name = "Advertising", Detail = "20% more customers" },
	{ Id = "Savings", Name = "Energy savings", Detail = "20% lower running costs" },
} :: { { Id: BusinessRules.Upgrade, Name: string, Detail: string } }

type Business = BusinessRules.Business
type Company = BusinessRules.Company
-- The company on the screen. Role is nil when it is the player's own.
type Shown = { OwnerId: number, OwnerName: string?, Role: BusinessRules.Role?, Company: Company }

local Module = {}

local player = Players.LocalPlayer

local function showOnMap(business: Business)
	for _, place in MapData.Places do
		if place.Kind == "Business" and place.Name == business.Name then
			NavigationClientService:SetWaypoint({
				Name = business.Name,
				Position = Vector2.new(place.X, place.Z),
			})
		end
	end
end

local function formatAge(time: number): string
	local minutes = math.max(0, (os.time() - time) // 60)
	if minutes < 60 then
		return `{minutes} min ago`
	elseif minutes < 60 * 24 then
		return `{minutes // 60} h ago`
	end
	return `{minutes // (60 * 24)} d ago`
end

local function addColumn(parent: Instance, x: number, width: number, top: number): ScrollingFrame
	local column = Panel.createList(
		UDim2.fromOffset(x, top),
		UDim2.fromOffset(width, PANEL_SIZE.Y - MARGIN - top),
		parent
	)
	column.Name = `List{x}`
	Panel.create("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, column)
	return column
end

local function addText(parent: Instance, text: string, order: number, color: Color3?)
	Panel.createLabel({
		Text = text,
		RichText = true,
		Size = UDim2.new(1, -10, 0, 26),
		LayoutOrder = order,
		TextSize = 17,
		TextColor3 = color or Panel.TextColor,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
end

local function addButton(
	parent: Instance,
	text: string,
	order: number,
	color: Color3,
	onPressed: (button: TextButton) -> ()
)
	local button = Panel.createButton(text, UDim2.new(1, -10, 0, 44), parent)
	button.Name = `{order}`
	button.LayoutOrder = order
	button.BackgroundColor3 = color
	button.Activated:Connect(function()
		onPressed(button)
	end)
end

local function buildAsync()
	local panel = Panel.newAsync("Business", PANEL_SIZE)
	local root = panel.Root
	local title = Panel.createLabel({
		Position = UDim2.fromOffset(16, 6),
		Size = UDim2.fromOffset(330, 26),
		TextSize = 20,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Panel.BoldFont,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
	local subtitle = Panel.createLabel({
		Position = UDim2.fromOffset(16, 31),
		Size = UDim2.fromOffset(330, 20),
		TextSize = 15,
		TextColor3 = Panel.MutedColor,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, root)
	local moneyLabel = Panel.createLabel({
		RichText = true,
		Position = UDim2.fromOffset(350, 8),
		Size = UDim2.fromOffset(160, 44),
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, root)
	local collectButton = Panel.createButton("Collect", UDim2.fromOffset(112, 44), root)
	collectButton.Position = UDim2.fromOffset(520, 8)
	local view = HomeView.create(
		UDim2.fromOffset(MARGIN, CARD_TOP),
		UDim2.fromOffset(380, PANEL_SIZE.Y - MARGIN - CARD_TOP),
		root
	)
	local sky = view.Parent :: Frame
	local page = Panel.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, root)

	local visit = nil :: BusinessClientService.Visit?
	local isAtOffice = false
	-- The owner whose company to show, when it isn't the player's own.
	local employerId = nil :: number?
	local openTab = "Stock"
	local render: () -> ()

	local function getShown(businessId: string): Shown?
		if employerId then
			for _, job in BusinessClientService:GetJobs() do
				if job.Id == businessId and job.OwnerId == employerId then
					return {
						OwnerId = job.OwnerId,
						OwnerName = job.OwnerName,
						Role = job.Role,
						Company = job.Company,
					}
				end
			end
			employerId = nil
		end
		local company = BusinessClientService:GetOwned()[businessId]
		return company and { OwnerId = player.UserId, Company = company }
	end

	local function fillForSale(business: Business, businessId: string)
		local column = addColumn(page, 404, 284, CARD_TOP)
		local chip = Panel.createLabel({
			Text = formatMoney(business.Price),
			Size = UDim2.new(1, -10, 0, 40),
			BackgroundTransparency = 0,
			BackgroundColor3 = Panel.MoneyColor,
			TextColor3 = Color3.fromRGB(24, 20, 12),
			TextSize = 24,
			Font = Panel.BoldFont,
		}, column)
		Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, chip)
		addButton(column, "Buy", 1, Panel.AccentColor, function(button)
			Panel.confirm(button, "Press again to buy", function()
				BusinessClientService:Request("Buy", businessId, player.UserId)
			end)
		end)
		local sales = business.Sales * (business.UnitPrice - business.UnitCost)
		local profit = formatMoney(sales - business.Upkeep)
		addText(column, `📈  Makes about {Panel.tint(profit, Panel.MoneyColor)} a minute`, 2)
		addText(column, `{business.Icon}  Sells {business.Units} you restock`, 3)
		addText(column, `💡  Costs {formatMoney(business.Upkeep)} a minute to run`, 4)
		addText(column, "🕒  Earns while you're in the game", 5)
		for index, job in BusinessClientService:GetJobs() do
			if job.Id == businessId then
				addButton(column, `Work for {job.OwnerName}`, 5 + index, Panel.TileColor, function()
					employerId = job.OwnerId
					render()
				end)
			end
		end
	end

	local function addCards(business: Business, company: Company)
		local staffCount = 0
		for _ in (company.Staff or {}) :: { [string]: any } do
			staffCount += 1
		end
		local capacity = BusinessRules.getCapacity(business, company)
		local isLow = company.Stock < capacity / 10
		local cards = {
			{ "📈", "Revenue", formatMoney(company.Revenue), Panel.MoneyColor },
			{ "💸", "Expenses", formatMoney(company.Expenses), Panel.DangerColor },
			{
				"📦",
				"Stock",
				`{company.Stock} / {capacity}`,
				if isLow then Panel.DangerColor else Panel.TextColor,
			},
			{ "👥", "Workers", `{staffCount} / {BusinessRules.MaxStaff}`, Panel.TextColor },
		} :: { { any } }
		local width = (PANEL_SIZE.X - MARGIN * 2 - GAP * 3) / 4
		for index, card in cards do
			local frame = Panel.createCard({
				Position = UDim2.fromOffset(MARGIN + (index - 1) * (width + GAP), CARD_TOP),
				Size = UDim2.fromOffset(width, CARD_HEIGHT),
			}, page)
			Panel.createLabel({
				Text = card[1],
				Position = UDim2.fromOffset(6, 0),
				Size = UDim2.new(0, 34, 1, 0),
				TextSize = 24,
			}, frame)
			for line = 2, 3 do
				Panel.createLabel({
					Text = card[line],
					Position = UDim2.fromOffset(46, if line == 2 then 7 else 27),
					Size = UDim2.new(1, -52, 0, if line == 2 then 18 else 24),
					TextSize = if line == 2 then 14 else 20,
					TextColor3 = if line == 2 then Panel.MutedColor else card[4],
					TextWrapped = false,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Font = if line == 2 then Panel.Font else Panel.BoldFont,
					TextXAlignment = Enum.TextXAlignment.Left,
				}, frame)
			end
		end
	end

	local function addTabs()
		local width = (PANEL_SIZE.X - MARGIN * 2 - GAP * (#TABS - 1)) / #TABS
		for index, tab in TABS do
			local button = Panel.createButton(
				`{tab.Icon}  {tab.Name}`,
				UDim2.fromOffset(width, TAB_HEIGHT),
				page
			)
			button.Name = `Tab{tab.Name}`
			button.Position = UDim2.fromOffset(MARGIN + (index - 1) * (width + GAP), TAB_TOP)
			button.BackgroundColor3 = if tab.Name == openTab
				then Panel.SelectedColor
				else Panel.TileColor
			button.Activated:Connect(function()
				openTab = tab.Name
				page:ClearAllChildren()
				render()
			end)
		end
	end

	local function addPrices(list: Instance, business: Business, id: string, shown: Shown)
		local level = shown.Company.PriceLevel or 0
		local options = {} :: { Panel.Option }
		for _, choice in { { "Lower", -1 }, { "Raise", 1 } } :: { { any } } do
			local newLevel = level + choice[2]
			if shown.Role ~= "Stocker" and BusinessRules.isPriceLevel(newLevel) then
				table.insert(options, {
					Text = choice[1],
					IsQuiet = true,
					OnPressed = function()
						BusinessClientService:Request("Price", id, shown.OwnerId, newLevel)
					end,
				})
			end
		end
		Panel.createRow(
			list,
			0,
			`Price {formatMoney(BusinessRules.getPrice(shown.Company, business.UnitPrice))}`,
			if level == 0
				then "Usual prices"
				else `{math.abs(level) * 10}% {if level > 0
					then "higher, fewer buy"
					else "lower, more buy"}`,
			options
		)
	end

	local function addDeliveries(list: Instance, business: Business, id: string, shown: Shown)
		for index, delivery in (shown.Company.Deliveries or {}) :: { BusinessRules.Delivery } do
			local isMine = delivery.Hauler == player.UserId
			local label = Panel.createLabel({
				Size = UDim2.new(1, -10, 0, 22),
				LayoutOrder = 10 + index * 2,
				TextSize = 16,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, list)
			local function update()
				local left = math.max(0, delivery.ArrivesAt - workspace:GetServerTimeNow())
				label.Text = if isMine
					then `🚚  You're bringing {delivery.Units}`
					elseif delivery.Hauler then `🚚  A worker is bringing {delivery.Units}`
					else `🚚  {delivery.Units} arrive in {math.floor(left / 60)}:{string.format(
						"%02d",
						math.floor(left % 60)
					)}`
			end
			update()
			task.spawn(function()
				while label.Parent do
					update()
					task.wait(0.5)
				end
			end)
			if isMine or not delivery.Hauler then
				local pay = formatMoney(BusinessRules.getHaulPay(business, delivery.Units))
				addButton(
					list,
					if isMine then "Let a truck bring it" else `Bring it yourself  +{pay}`,
					11 + index * 2,
					Panel.TileColor,
					function()
						BusinessClientService:Request("Haul", id, shown.OwnerId, delivery.Units)
					end
				)
			end
		end
	end

	local function fillStock(business: Business, id: string, shown: Shown)
		local company = shown.Company
		local facts = addColumn(page, MARGIN, 380, PAGE_TOP)
		addPrices(facts, business, id, shown)
		local sales = BusinessRules.getSales(business, company)
		addText(
			facts,
			`{business.Icon}  Sells about {math.round(sales * 10) / 10} {business.Units} a minute`,
			1
		)
		addText(facts, `💵  Each one costs you {formatMoney(business.UnitCost)}`, 2)
		addText(
			facts,
			`💡  {formatMoney(BusinessRules.getUpkeep(business, company))} a minute to run`,
			3
		)
		local minutes = math.ceil(company.Stock / sales)
		addText(
			facts,
			if company.Stock > 0 then `⏳  Runs out in {minutes} min` else "⏳  Out of stock",
			4,
			if company.Stock > 0 then nil else Panel.DangerColor
		)
		local orders = addColumn(page, 404, 284, PAGE_TOP)
		addDeliveries(orders, business, id, shown)
		if not isAtOffice then
			addText(orders, "Order at the business stand.", 1, Panel.MutedColor)
			return
		end
		local isShort = false
		for index, share in { 1, 0.25 } do
			local units = BusinessRules.getOrder(business, company, share)
			if units < 1 then
				addText(orders, "No room for more stock.", 1, Panel.MutedColor)
				return
			end
			local cost = units * business.UnitCost
			isShort = isShort or company.Till < cost
			addButton(
				orders,
				if share == 1
					then `Fill up  {formatMoney(cost)}`
					else `Order {units}  {formatMoney(cost)}`,
				index,
				if share == 1 then Panel.AccentColor else Panel.TileColor,
				function()
					BusinessClientService:Request("Order", id, shown.OwnerId, share)
				end
			)
		end
		if isShort then
			addText(
				orders,
				if shown.Role
					then "Workers order with till money only."
					else "You pay if the till is short.",
				3,
				Panel.MutedColor
			)
		end
	end

	local function fillWorkers(id: string, shown: Shown)
		local list = addColumn(page, MARGIN, PANEL_SIZE.X - MARGIN * 2, PAGE_TOP)
		local staff: { [string]: { Name: string, Role: BusinessRules.Role } } = shown.Company.Staff
			or {}
		local order = 0
		local function addPerson(name: string, detail: string, options: { Panel.Option })
			order += 1
			Panel.createRow(list, order, name, detail, options)
		end
		for userId, worker in staff do
			local workerId = tonumber(userId) :: number
			local isManager = worker.Role == "Manager"
			local options = if shown.Role
				then {}
				else {
					{
						Text = if isManager then "Demote" else "Promote",
						IsQuiet = true,
						OnPressed = function()
							BusinessClientService:Request(
								if isManager then "Demote" else "Promote",
								id,
								shown.OwnerId,
								workerId
							)
						end,
					},
					{
						Text = "Remove",
						IsQuiet = true,
						OnPressed = function()
							BusinessClientService:Request("Fire", id, shown.OwnerId, workerId)
						end,
					},
				}
			addPerson(
				worker.Name,
				if isManager
					then "Manager: stock, prices, upgrades, and opening"
					else "Stocker: orders stock, and is paid to haul it",
				options
			)
		end
		if shown.Role then
			return
		end
		local isAlone = true
		for _, other in Players:GetPlayers() do
			if other ~= player and not staff[tostring(other.UserId)] then
				isAlone = false
				addPerson(other.DisplayName, "In the game now", {
					{
						Text = "Hire",
						OnPressed = function()
							BusinessClientService:Request("Hire", id, shown.OwnerId, other.UserId)
						end,
					},
				})
			end
		end
		if isAlone then
			addText(list, "Players who join show up here, ready to hire.", 100, Panel.MutedColor)
		end
	end

	local function fillRecords(company: Company)
		local list = addColumn(page, MARGIN, PANEL_SIZE.X - MARGIN * 2, PAGE_TOP)
		if #company.Records == 0 then
			addText(list, "Sales and costs show up here.", 1, Panel.MutedColor)
		end
		for index = #company.Records, 1, -1 do
			local entry = company.Records[index]
			local row = Panel.createCard({
				Size = UDim2.new(1, -10, 0, 36),
				LayoutOrder = -index,
			}, list)
			Panel.createLabel({
				Text = entry.Text,
				Position = UDim2.fromOffset(12, 0),
				Size = UDim2.new(0.5, -12, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
			}, row)
			Panel.createLabel({
				Text = formatAge(entry.Time),
				Position = UDim2.fromScale(0.5, 0),
				Size = UDim2.fromScale(0.2, 1),
				TextSize = 14,
				TextColor3 = Panel.MutedColor,
			}, row)
			Panel.createLabel({
				Text = if entry.Amount > 0
					then `+{formatMoney(entry.Amount)}`
					else formatMoney(entry.Amount),
				Position = UDim2.fromScale(0.7, 0),
				Size = UDim2.new(0.3, -12, 1, 0),
				TextColor3 = if entry.Amount > 0 then Panel.MoneyColor else Panel.DangerColor,
				Font = Panel.BoldFont,
				TextXAlignment = Enum.TextXAlignment.Right,
			}, row)
		end
	end

	local function fillSettings(business: Business, id: string, shown: Shown)
		local company = shown.Company
		local upgrades = addColumn(page, MARGIN, 440, PAGE_TOP)
		for index, upgrade in UPGRADES do
			local level = BusinessRules.getLevel(company, upgrade.Id)
			local price = BusinessRules.getUpgradePrice(business, company, upgrade.Id)
			local options = {} :: { Panel.Option }
			if price and isAtOffice and shown.Role ~= "Stocker" then
				table.insert(options, {
					Text = formatMoney(price),
					OnPressed = function()
						BusinessClientService:Request("Upgrade", id, shown.OwnerId, upgrade.Id)
					end,
				})
			end
			Panel.createRow(
				upgrades,
				index,
				`{upgrade.Name}  {level} / {BusinessRules.MaxLevel}`,
				if price then upgrade.Detail else "Best level",
				options
			)
		end
		local actions = addColumn(page, 464, 224, PAGE_TOP)
		if shown.Role ~= "Stocker" then
			local action: "Open" | "Close" = if company.IsClosed then "Open" else "Close"
			addButton(
				actions,
				if company.IsClosed then "Open up" else "Close for now",
				1,
				if company.IsClosed then Panel.AccentColor else Panel.TileColor,
				function()
					BusinessClientService:Request(action, id, shown.OwnerId)
				end
			)
		end
		if not isAtOffice then
			addText(actions, "Upgrade at the stand.", 2, Panel.MutedColor)
		elseif not shown.Role then
			local amount = math.round(business.Price * BusinessCatalog.SaleShare) + company.Till
			addButton(actions, `Sell {formatMoney(amount)}`, 2, Panel.TileColor, function(button)
				Panel.confirm(button, "Press again to sell", function()
					BusinessClientService:Request("Sell", id, player.UserId)
				end)
			end)
		end
	end

	-- Drawn again whenever the company changes, keeping a controller on the same button
	-- and lists where they were scrolled to.
	render = function()
		local business = visit and BusinessCatalog.Businesses[visit.Id]
		if not visit or not business then
			return
		end
		local selected = GuiService.SelectedObject
		local selectedName = selected and selected:IsDescendantOf(page) and selected.Name
		local scrolled = {} :: { [string]: Vector2 }
		for _, list in page:GetChildren() do
			if list:IsA("ScrollingFrame") then
				scrolled[list.Name] = list.CanvasPosition
			end
		end
		local shown = getShown(visit.Id)
		title.Text = `{business.Icon} {business.Name}`
		page:ClearAllChildren()
		sky.Visible = shown == nil
		collectButton.Visible = shown ~= nil and not shown.Role and isAtOffice
		moneyLabel.Size = UDim2.fromOffset(if collectButton.Visible then 160 else 280, 44)
		if shown then
			local company = shown.Company
			local state = if company.IsClosed
				then "Closed"
				elseif company.Stock == 0 then "Out of stock"
				else "Open"
			subtitle.Text = if shown.Role
				then `You're a {string.lower(shown.Role)} for {shown.OwnerName}. {state}`
				else `Owned by you. {state}`
			moneyLabel.Text = `Till {Panel.tint(formatMoney(company.Till), Panel.MoneyColor)}`
			addCards(business, company)
			addTabs()
			if openTab == "Stock" then
				fillStock(business, visit.Id, shown)
			elseif openTab == "Workers" then
				fillWorkers(visit.Id, shown)
			elseif openTab == "Records" then
				fillRecords(company)
			else
				fillSettings(business, visit.Id, shown)
			end
		else
			subtitle.Text = `{business.Kind}, {business.Area}`
			local account = CurrencyClientService:GetAccount()
			moneyLabel.Text = `Bank {Panel.tint(formatMoney(account.Bank), Panel.MoneyColor)}`
			fillForSale(business, visit.Id)
		end
		for name, position in scrolled do
			local list = page:FindFirstChild(name) :: ScrollingFrame?
			if list then
				list.CanvasPosition = position
			end
		end
		if selectedName then
			GuiService.SelectedObject = (
				page:FindFirstChild(selectedName, true) or panel.CloseButton
			) :: GuiObject
		end
	end

	local function open(newVisit: BusinessClientService.Visit, isNear: boolean, ownerId: number?)
		visit, isAtOffice, employerId, openTab = newVisit, isNear, ownerId, "Stock"
		HomeView.show(view, newVisit.Id)
		render()
		panel:Open(
			page:FindFirstChildWhichIsA("TextButton", true),
			if isNear then { Position = newVisit.Position, Distance = newVisit.Distance } else nil
		)
	end

	local function renderApp(list: ScrollingFrame)
		local order = 0
		local function add(
			id: string,
			name: string,
			detail: string,
			canManage: boolean,
			ownerId: number?
		)
			order += 1
			local business = BusinessCatalog.Businesses[id] :: Business
			local options = {
				{
					Text = "Show me",
					IsQuiet = canManage,
					OnPressed = function()
						showOnMap(business)
					end,
				},
			} :: { Panel.Option }
			if canManage then
				table.insert(options, {
					Text = "Manage",
					OnPressed = function()
						open({ Id = id, Position = Vector3.zero, Distance = 0 }, false, ownerId)
					end,
				})
			end
			Panel.createRow(list, order, name, detail, options)
		end
		local owned = BusinessClientService:GetOwned()
		local forSale = {} :: { { Id: string, Business: Business } }
		for id, business in BusinessCatalog.Businesses :: { [string]: Business } do
			local company = owned[id]
			if company then
				add(
					id,
					`{business.Icon} {business.Name}`,
					`Yours. Till {formatMoney(company.Till)}, stock {company.Stock}`,
					true
				)
			else
				table.insert(forSale, { Id = id, Business = business })
			end
		end
		for _, job in BusinessClientService:GetJobs() do
			local business = BusinessCatalog.Businesses[job.Id]
			if business then
				add(
					job.Id,
					`{business.Icon} {business.Name}`,
					`{job.Role} for {job.OwnerName}`,
					true,
					job.OwnerId
				)
			end
		end
		table.sort(forSale, function(first, second)
			if first.Business.Price ~= second.Business.Price then
				return first.Business.Price < second.Business.Price
			end
			return first.Id < second.Id
		end)
		for _, entry in forSale do
			local business = entry.Business
			add(
				entry.Id,
				`{business.Icon} {business.Name}`,
				`{formatMoney(business.Price)}  {business.Kind}, {business.Area}`,
				false
			)
		end
	end

	collectButton.Activated:Connect(function()
		if visit then
			BusinessClientService:Request("Collect", visit.Id, player.UserId)
		end
	end)
	panel.OnClosed = function()
		HomeView.show(view, nil)
	end
	local function refresh()
		if panel:IsOpen() then
			render()
		end
		PhoneClientService:Refresh(APP_NAME)
	end
	BusinessClientService:ObserveOpened(function(newVisit)
		open(newVisit, true)
	end)
	BusinessClientService:ObserveChanged(refresh)
	Players.PlayerAdded:Connect(refresh)
	Players.PlayerRemoving:Connect(function()
		-- The player who leaves is still in the list until this is over.
		task.defer(refresh)
	end)
	PhoneClientService:AddApp({ Name = APP_NAME, Icon = "🏪", Order = 3.6, Render = renderApp })
end

function Module:Init()
	task.spawn(buildAsync)
end

return Module

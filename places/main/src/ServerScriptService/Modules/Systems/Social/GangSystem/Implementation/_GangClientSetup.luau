--!strict

const GuiService = game:GetService("GuiService")
const Players = game:GetService("Players")

const GangCatalog = require("./GangCatalog")
const GangClientService = require("../SystemPackage/GangClientService")
const GangProgress = require("../SystemPackage/GangProgress")
const GangRules = require("../SystemPackage/GangRules")
const GangStashPanel = require("./GangStashPanel")
const NavigationClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NavigationClientService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PhoneClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/PhoneClientService"
)
const RaidClientService = require(
	"@game/ServerScriptService/Modules/Systems/Social/RaidSystem/SystemPackage/RaidClientService"
)
const RaidRules =
	require("@game/ServerScriptService/Modules/Systems/Social/RaidSystem/SystemPackage/RaidRules")
const TerritoryCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Social/TerritorySystem/Implementation/TerritoryCatalog"
)
const TerritoryClientService = require(
	"@game/ServerScriptService/Modules/Systems/Social/TerritorySystem/SystemPackage/TerritoryClientService"
)
const TerritoryRules = require(
	"@game/ServerScriptService/Modules/Systems/Social/TerritorySystem/SystemPackage/TerritoryRules"
)
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const PANEL_SIZE = Vector2.new(660, 400)
const TAB_WIDTH, TAB_HEIGHT = 150, 46
const PAGE_X, PAGE_WIDTH = 176, 472
const ROW_HEIGHT = 46
const TILE, EMBLEM_WIDTH = 50, 70
const LEFT = Enum.TextXAlignment.Left
const DARK = Color3.fromRGB(8, 24, 28)
-- From above. The server checks the distance to the door itself.
const BUY_DISTANCE = 60

const PERMISSION_TEXTS = {
	Invite = { Title = "Invite people", Short = "invites" },
	Withdraw = { Title = "Take money out", Short = "money" },
	UseStash = { Title = "Use the stash", Short = "stash" },
	Upgrade = { Title = "Buy upgrades", Short = "upgrades" },
	Raid = { Title = "Start raids", Short = "raids" },
} :: { [string]: { Title: string, Short: string } }

type Page =
	"Roster"
	| "Money"
	| "Headquarters"
	| "Territory"
	| "Raids"
	| "Progress"
	| "Look"
	| "Start"
	| "Invitations"
	| "Invite"
	| "Person"

local Module = {}

local me = Players.LocalPlayer
local page = "Roster" :: Page
-- Who the Person page is about.
local personId = 0
local look = { Emblem = GangCatalog.Emblems[1], Color = GangCatalog.Colors[1].Id }
-- Kept here, because every change draws the page again.
local typedName, typedAmount = "", ""

-- 1234567 becomes "1,234,567".
local function formatNumber(number: number): string
	return (string.gsub(formatMoney(number), "%$", ""))
end

local function createEmblem(emblem: string, color: string, size: number, parent: Instance): Frame
	local tile = Panel.createCard({
		Name = "Emblem",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = GangCatalog.getColor(color):Lerp(DARK, 0.55),
	}, parent)
	Panel.createLabel({
		Text = emblem,
		Size = UDim2.fromScale(1, 1),
		TextSize = math.floor(size * 0.6),
	}, tile)
	return tile
end

local function createBox(placeholder: string, text: string, parent: Instance): TextBox
	local box = Panel.create("TextBox", {
		BackgroundColor3 = Panel.TileColor,
		TextColor3 = Panel.TextColor,
		PlaceholderColor3 = Panel.MutedColor,
		PlaceholderText = placeholder,
		Text = text,
		TextSize = 20,
		Font = Panel.BoldFont,
		ClearTextOnFocus = false,
	}, parent)
	Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, box)
	Panel.create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		Color = Panel.BorderColor,
	}, box)
	return box
end

-- Covers a look that needs a higher level.
local function addLock(button: TextButton, level: number)
	button.AutoButtonColor = false
	button.Selectable = false
	button.BackgroundTransparency = 0.6
	button.TextTransparency = 0.6
	Panel.createLabel({
		Text = `Lv {level}`,
		Size = UDim2.fromScale(1, 1),
		TextSize = 16,
		Font = Panel.BoldFont,
		TextStrokeTransparency = 0.3,
	}, button)
end

-- What someone of this rank can do, in a few words.
local function describeRank(gang: GangRules.Gang, rank: GangRules.Rank): string
	local words = {}
	for index = 1, #GangRules.Delegated do
		local permission: GangRules.Permission = GangRules.Delegated[index] :: any
		if GangRules.can(gang, rank, permission) then
			table.insert(words, PERMISSION_TEXTS[permission].Short)
		end
	end
	return if #words > 0 then `Can use: {table.concat(words, ", ")}` else "Puts money in"
end

-- Asks before doing what a row's button says.
local function confirmIn(list: Instance, buttonName: string, onConfirmed: () -> ())
	local button = list:FindFirstChild(buttonName, true)
	if button and button:IsA("TextButton") then
		Panel.confirm(button, "Sure?", onConfirmed)
	end
end

local function buildAsync()
	local panel = Panel.newAsync("Gang", PANEL_SIZE)
	local root = panel.Root
	local view = GangClientService:GetView()
	local content = Panel.create("Frame", {
		Name = "Content",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, root) :: Frame
	local render: () -> ()
	local drawnPage = nil :: Page?

	local function show(newPage: Page)
		page = newPage
		render()
		if newPage == "Raids" then
			RaidClientService:RequestRivals()
		end
	end

	local function addList(height: number, y: number?): ScrollingFrame
		local list = Panel.createList(
			UDim2.fromOffset(PAGE_X, y or 66),
			UDim2.fromOffset(PAGE_WIDTH, height),
			content
		)
		Panel.create("UIListLayout", {
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, list)
		return list
	end

	local function addButton(text: string, x: number, y: number, width: number): TextButton
		local button = Panel.createButton(text, UDim2.fromOffset(width, 50), content)
		button.Name = text
		button.Position = UDim2.fromOffset(x, y)
		return button
	end

	local function addBack(width: number)
		local button = addButton("Back", PAGE_X, 338, width)
		button.BackgroundColor3 = Panel.TileColor
		button.Activated:Connect(function()
			show("Roster")
		end)
	end

	-- Rows of emblems, and then of colors. A new gang sees only what it can have.
	local function addLookPicker(y: number, gang: GangRules.Gang?, onPicked: () -> ())
		local level = if gang then GangProgress.getLevel(gang) else 1
		local rows = 0
		for index, emblem in GangCatalog.Emblems do
			local needed = GangCatalog.getLookLevel(emblem)
			if not gang and needed > 1 then
				continue
			end
			local column, row = (index - 1) % 6, (index - 1) // 6
			rows = row + 1
			local button = Panel.createButton(emblem, UDim2.fromOffset(EMBLEM_WIDTH, TILE), content)
			button.Name = emblem
			button.Position =
				UDim2.fromOffset(PAGE_X + column * (EMBLEM_WIDTH + 8), y + row * (TILE + 8))
			button.TextSize = 28
			button.BackgroundColor3 = if look.Emblem == emblem
				then Panel.SelectedColor
				else Panel.TileColor
			if needed > level then
				addLock(button, needed)
				continue
			end
			button.Activated:Connect(function()
				look.Emblem = emblem
				onPicked()
			end)
		end
		for index, entry in GangCatalog.Colors do
			local needed = GangCatalog.getLookLevel(entry.Id)
			if not gang and needed > 1 then
				continue
			end
			local column, row = (index - 1) % 8, (index - 1) // 8
			local isPicked = look.Color == entry.Id
			local button = Panel.create("TextButton", {
				Name = entry.Id,
				Text = if isPicked then "✓" else "",
				TextSize = 24,
				TextColor3 = DARK,
				Font = Panel.BoldFont,
				BackgroundColor3 = entry.Color,
				Size = UDim2.fromOffset(TILE, 44),
				Position = UDim2.fromOffset(
					PAGE_X + column * (TILE + 8),
					y + rows * (TILE + 8) + 4 + row * 50
				),
			}, content)
			Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, button)
			if needed > level then
				addLock(button, needed)
				continue
			end
			button.Activated:Connect(function()
				look.Color = entry.Id
				onPicked()
			end)
		end
	end

	local function renderStart()
		local nameBox = createBox("Name your gang", typedName, content)
		nameBox.Name = "GangName"
		nameBox.Position = UDim2.fromOffset(PAGE_X, 66)
		nameBox.Size = UDim2.fromOffset(PAGE_WIDTH - 10, 48)
		nameBox:GetPropertyChangedSignal("Text"):Connect(function()
			typedName = nameBox.Text
		end)
		addLookPicker(128, nil, render)
		local price = formatMoney(GangCatalog.Price)
		local button = addButton(`Start gang  {price}`, PAGE_X, 338, PAGE_WIDTH - 10)
		button.Activated:Connect(function()
			Panel.confirm(button, `Pay {price}? Press again`, function()
				GangClientService:Request("Create", typedName, look.Emblem, look.Color)
			end)
		end)
	end

	local function renderInvitations()
		local list = addList(320)
		for index, invite in view.Invites do
			Panel.createRow(
				list,
				index,
				`{invite.Emblem} {invite.GangName}`,
				`From {invite.From}`,
				{
					{
						Text = "No thanks",
						IsQuiet = true,
						OnPressed = function()
							GangClientService:Request("Decline", invite.GangId)
						end,
					},
					{
						Text = "Join",
						OnPressed = function()
							GangClientService:Request("Join", invite.GangId)
						end,
					},
				}
			)
		end
		if #view.Invites == 0 then
			Panel.createRow(list, 1, "No invitations", "Captains and up can invite you", {})
		end
	end

	local function renderRoster(gang: GangRules.Gang, mine: GangRules.Member)
		local list = addList(258)
		for id, member in gang.Members do
			local userId = tonumber(id) :: number
			-- Highest rank first, and then by name.
			local order = #GangRules.Ranks - (table.find(GangRules.Ranks, member.Rank) or 0)
			local canManage = GangRules.canRemove(mine.Rank, member.Rank)
			local row = Panel.createCard({
				Size = UDim2.new(1, -10, 0, ROW_HEIGHT),
				LayoutOrder = order * 1000 + string.byte(string.lower(member.Name), 1),
			}, list)
			Panel.create("ImageLabel", {
				Image = `rbxthumb://type=AvatarHeadShot&id={math.max(userId, 1)}&w=48&h=48`,
				Size = UDim2.fromOffset(40, 40),
				Position = UDim2.fromOffset(8, 3),
				BackgroundTransparency = 1,
			}, row)
			Panel.createLabel({
				Text = member.Name,
				Position = UDim2.fromOffset(58, 0),
				Size = UDim2.new(1, -310, 1, 0),
				TextSize = 18,
				TextWrapped = false,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextXAlignment = LEFT,
			}, row)
			Panel.createLabel({
				Text = if userId == me.UserId
					then "You"
					elseif Players:GetPlayerByUserId(userId) then "● Here"
					else "",
				Position = UDim2.new(1, -250, 0, 0),
				Size = UDim2.new(0, 60, 1, 0),
				TextColor3 = Panel.AccentColor,
				TextSize = 15,
			}, row)
			Panel.createLabel({
				Text = member.Rank,
				Position = UDim2.new(1, -186, 0, 0),
				Size = UDim2.new(0, 90, 1, 0),
				TextColor3 = if member.Rank == "Leader" then Panel.MoneyColor else Panel.MutedColor,
				Font = Panel.BoldFont,
			}, row)
			if canManage then
				local button = Panel.createButton("Manage", UDim2.fromOffset(84, 40), row)
				button.Name = `Manage{id}`
				button.Position = UDim2.new(1, -88, 0, 3)
				button.BackgroundColor3 = Panel.TileColor
				button.TextSize = 16
				button.Activated:Connect(function()
					personId = userId
					show("Person")
				end)
			end
		end
		local leave = addButton("Leave", PAGE_X + 236, 338, 226)
		leave.BackgroundColor3 = Panel.DangerColor
		leave.Activated:Connect(function()
			Panel.confirm(leave, "Leave? Press again", function()
				GangClientService:Request("Leave")
			end)
		end)
		if GangRules.can(gang, mine.Rank, "Invite") then
			addButton("Invite", PAGE_X, 338, 226).Activated:Connect(function()
				show("Invite")
			end)
		end
	end

	local function renderPerson(gang: GangRules.Gang, mine: GangRules.Member)
		local person = gang.Members[tostring(personId)]
		if not person then
			show("Roster")
			return
		end
		local list = addList(258)
		for index = #GangRules.Ranks, 1, -1 do
			local rank: GangRules.Rank = GangRules.Ranks[index] :: any
			if not GangRules.canSetRank(mine.Rank, person.Rank, rank) then
				continue
			end
			local isHandOver = rank == "Leader"
			Panel.createRow(
				list,
				-index,
				rank,
				if isHandOver then "Hands the gang to them" else describeRank(gang, rank),
				{
					{
						Text = if isHandOver then "Hand over" else "Choose",
						IsQuiet = isHandOver,
						OnPressed = function()
							local function choose()
								GangClientService:Request("SetRank", personId, rank)
								show("Roster")
							end
							if isHandOver then
								confirmIn(list, `{-index}Hand over`, choose)
							else
								choose()
							end
						end,
					},
				}
			)
		end
		Panel.createRow(list, -100, person.Name, `{person.Rank} of {gang.Name}`, {})
		addBack(226)
		local remove = addButton("Remove", PAGE_X + 236, 338, 226)
		remove.BackgroundColor3 = Panel.DangerColor
		remove.Activated:Connect(function()
			Panel.confirm(remove, "Remove? Press again", function()
				GangClientService:Request("Remove", personId)
				show("Roster")
			end)
		end)
	end

	local function renderInvite(gang: GangRules.Gang)
		local list = addList(258)
		local order = 0
		for _, other in Players:GetPlayers() do
			if other == me or gang.Members[tostring(other.UserId)] then
				continue
			end
			order += 1
			local isFree = other:GetAttribute("GangId") == nil
			Panel.createRow(
				list,
				order,
				other.DisplayName,
				if isFree then "Not in a gang" else "In another gang",
				if isFree
					then {
						{
							Text = "Invite",
							OnPressed = function()
								GangClientService:Request("Invite", other)
							end,
						},
					}
					else {}
			)
		end
		if order == 0 then
			Panel.createRow(list, 1, "Nobody to invite", "People on this server show up here", {})
		end
		addBack(PAGE_WIDTH - 10)
	end

	local function renderMoney(gang: GangRules.Gang, mine: GangRules.Member)
		local card = Panel.createCard({
			Position = UDim2.fromOffset(PAGE_X, 66),
			Size = UDim2.fromOffset(PAGE_WIDTH - 10, 92),
		}, content)
		Panel.createLabel({
			Text = "Gang funds",
			Position = UDim2.fromOffset(16, 12),
			Size = UDim2.new(1, -32, 0, 22),
			TextColor3 = Panel.MutedColor,
			TextXAlignment = LEFT,
		}, card)
		Panel.createLabel({
			Text = formatMoney(gang.Funds),
			Position = UDim2.fromOffset(16, 38),
			Size = UDim2.new(1, -32, 0, 40),
			TextSize = 34,
			TextColor3 = Panel.MoneyColor,
			Font = Panel.BoldFont,
			TextXAlignment = LEFT,
		}, card)
		local box = createBox("Amount", typedAmount, content)
		box.Name = "Amount"
		box.Position = UDim2.fromOffset(PAGE_X, 170)
		box.Size = UDim2.fromOffset(PAGE_WIDTH - 10, 50)
		box:GetPropertyChangedSignal("Text"):Connect(function()
			typedAmount = box.Text
		end)
		local canWithdraw = GangRules.can(gang, mine.Rank, "Withdraw")
		local function addMove(text: string, action: string, x: number, width: number): TextButton
			local button = addButton(text, x, 232, width)
			button.Activated:Connect(function()
				-- Players type "$1,000" as readily as "1000".
				local amount = tonumber((string.gsub(typedAmount, "[$,%s]", "")))
				typedAmount = ""
				box.Text = ""
				GangClientService:Request(action, amount or 0)
			end)
			return button
		end
		addMove("Put in", "Deposit", PAGE_X, if canWithdraw then 226 else PAGE_WIDTH - 10)
		if canWithdraw then
			addMove("Take out", "Withdraw", PAGE_X + 236, 226).BackgroundColor3 = Panel.TileColor
		end
		Panel.createLabel({
			Text = if canWithdraw
				then "Everyone can put money in."
				else `You need the rank of {GangRules.getNeededRank(gang, "Withdraw")} to take money out.`,
			Position = UDim2.fromOffset(PAGE_X, 296),
			Size = UDim2.fromOffset(PAGE_WIDTH - 10, 44),
			TextColor3 = Panel.MutedColor,
			TextXAlignment = LEFT,
		}, content)
	end

	local function addHeadquartersChoice(
		list: ScrollingFrame,
		order: number,
		entry: GangCatalog.Headquarters,
		canBuy: boolean
	)
		local position = me.Character and me.Character:GetPivot().Position
		local offset = position and Vector2.new(position.X, position.Z) - entry.Position
		local isNear = offset ~= nil and offset.Magnitude < BUY_DISTANCE
		-- The one they stand at comes first.
		order = if isNear then 0 else order
		local options: { Panel.Option } = {
			{
				Text = "Show way",
				IsQuiet = true,
				OnPressed = function()
					NavigationClientService:SetWaypoint({
						Name = entry.Name,
						Position = entry.Position,
					})
					panel:Close()
				end,
			},
		}
		if isNear and canBuy then
			table.insert(options, {
				Text = "Buy",
				OnPressed = function()
					confirmIn(list, `{order}Buy`, function()
						GangClientService:Request("BuyHeadquarters", entry.Id)
					end)
				end,
			})
		end
		local price = formatMoney(entry.Price)
		Panel.createRow(list, order, entry.Name, `{price}  ·  {entry.Area}`, options)
	end

	local function addUpgrade(
		list: ScrollingFrame,
		order: number,
		gang: GangRules.Gang,
		upgrade: GangCatalog.Upgrade,
		canUpgrade: boolean
	)
		local level = GangRules.getLevel(gang, upgrade.Id)
		local price = upgrade.Prices[level + 1]
		local detail = if upgrade.Id == "Stash"
			then `Holds {GangRules.getStashSize(gang)} items`
			elseif upgrade.Id == "Crew" then `Room for {GangRules.getMaxMembers(gang)} members`
			elseif level > 0 then "Bring your cars out at the door"
			else "Lets members bring cars out at the door"
		local text = if price then formatMoney(price) else "Done"
		Panel.createRow(
			list,
			order,
			`{upgrade.Icon} {upgrade.Name}`,
			if price and level > 0 then `{detail}. Level {level} of {#upgrade.Prices}` else detail,
			if price and canUpgrade
				then {
					{
						Text = text,
						OnPressed = function()
							confirmIn(list, `{order}{text}`, function()
								GangClientService:Request("Upgrade", upgrade.Id)
							end)
						end,
					},
				}
				else {}
		)
	end

	local function renderHeadquarters(gang: GangRules.Gang, mine: GangRules.Member)
		local list = addList(322)
		local canManage = GangRules.can(gang, mine.Rank, "ManageHeadquarters")
		local own = gang.Headquarters and GangCatalog.getHeadquarters(gang.Headquarters)
		if not own then
			Panel.createRow(
				list,
				-1,
				"Choose a headquarters",
				"The leader buys it at its door with the gang's money",
				{}
			)
			for order, entry in GangCatalog.Headquarters do
				addHeadquartersChoice(list, order, entry, canManage)
			end
			return
		end
		local refund = formatMoney(math.round(own.Price * GangCatalog.SaleShare))
		local options: { Panel.Option } = {
			{
				Text = "Show way",
				OnPressed = function()
					NavigationClientService:SetWaypoint({
						Name = own.Name,
						Position = own.Position,
					})
					panel:Close()
				end,
			},
		}
		if canManage then
			table.insert(options, 1, {
				Text = "Sell",
				IsQuiet = true,
				OnPressed = function()
					confirmIn(list, "1Sell", function()
						GangClientService:Request("SellHeadquarters", own.Id)
					end)
				end,
			})
		end
		Panel.createRow(
			list,
			1,
			own.Name,
			if canManage then `Sells for {refund}` else own.Area,
			options
		)
		local canUpgrade = GangRules.can(gang, mine.Rank, "Upgrade")
		for index, upgrade in GangCatalog.Upgrades do
			addUpgrade(list, 10 + index, gang, upgrade, canUpgrade)
		end
		for index = 1, #GangRules.Delegated do
			local permission: GangRules.Permission = GangRules.Delegated[index] :: any
			local rank = GangRules.getNeededRank(gang, permission)
			local next = (table.find(GangRules.Ranks, rank) or 0) % #GangRules.Ranks + 1
			Panel.createRow(
				list,
				20 + index,
				PERMISSION_TEXTS[permission].Title,
				if rank == "Leader" then "Only the leader" else `{rank} and up`,
				if mine.Rank == "Leader"
					then {
						{
							Text = "Change",
							IsQuiet = true,
							OnPressed = function()
								GangClientService:Request(
									"SetPermission",
									permission,
									GangRules.Ranks[next]
								)
							end,
						},
					}
					else {}
			)
		end
	end

	local function renderTerritory(gang: GangRules.Gang)
		local list = addList(322)
		local held = 0
		for order, territory in TerritoryClientService:GetAll() do
			local isOurs = territory.HolderId == gang.Id
			held += if isOurs then 1 else 0
			local left = math.ceil((territory.LockedUntil - workspace:GetServerTimeNow()) / 60)
			local detail = `Held by {territory.HolderName}`
			if territory.HolderId == "" then
				detail = "Free to take"
			elseif isOurs then
				detail = "Held by your gang"
			elseif left > 0 then
				detail ..= `, opens in {left} min`
			end
			Panel.createRow(
				list,
				order,
				`{if territory.Emblem ~= "" then territory.Emblem else "🚩"} {territory.Name}`,
				detail,
				{
					{
						Text = "Show way",
						IsQuiet = true,
						OnPressed = function()
							NavigationClientService:SetWaypoint({
								Name = territory.Name,
								Position = Vector2.new(territory.Position.X, territory.Position.Z),
							})
							panel:Close()
						end,
					},
				}
			)
		end
		Panel.createRow(
			list,
			0,
			`You hold {held} of {TerritoryRules.MaxHeld}`,
			`Each pays {formatMoney(TerritoryCatalog.getPay(GangProgress.getLevel(gang)))} every {TerritoryRules.PaySeconds / 60} minutes`,
			{}
		)
	end

	local function renderRaids(gang: GangRules.Gang, mine: GangRules.Member)
		local list = addList(322)
		local safe = math.ceil(((gang.SafeUntil or 0) - workspace:GetServerTimeNow()) / 60)
		local title, detail = "Your gang can be raided", "Only while one of you is in the game"
		if not gang.Headquarters then
			title, detail = "Get a headquarters first", "Without one you can't raid or be raided"
		elseif safe > 0 then
			title, detail = `Your gang is safe for {safe} min`, "Starting a raid ends that"
		end
		Panel.createRow(list, 0, title, detail, {})
		Panel.createRow(
			list,
			1,
			`Steal up to {RaidRules.Crates} crates from a rival`,
			`Each is worth 2% of their money, {formatMoney(RaidRules.getCrateValue(math.huge))} at most`,
			{}
		)
		local canRaid = GangRules.can(gang, mine.Rank, "Raid")
		local rivals = RaidClientService:GetRivals()
		if #rivals == 0 then
			Panel.createRow(list, 2, "No rivals here", "Gangs with a headquarters show up here", {})
		end
		for index, rival in rivals do
			local order = 1 + index
			local people = if rival.People == 1 then "1 person" else `{rival.People} people`
			Panel.createRow(
				list,
				order,
				`{rival.Emblem} {rival.Name}`,
				rival.Problem or `{people} here  ·  {rival.Headquarters}`,
				if canRaid and not rival.Problem
					then {
						{
							Text = "Raid",
							OnPressed = function()
								confirmIn(list, `{order}Raid`, function()
									RaidClientService:Raid(rival.Id)
								end)
							end,
						},
					}
					else {}
			)
		end
	end

	local function renderLook(gang: GangRules.Gang)
		look.Emblem, look.Color = gang.Emblem, gang.Color
		addLookPicker(66, gang, function()
			GangClientService:Request("SetLook", look.Emblem, look.Color)
		end)
		-- Beside the second row of colors.
		local back = addButton("Back", PAGE_X + 3 * (TILE + 8), 294, 288)
		back.BackgroundColor3 = Panel.TileColor
		back.Activated:Connect(function()
			show("Progress")
		end)
	end

	local function addLevelCard(gang: GangRules.Gang)
		local level, reputation = GangProgress.getLevel(gang), GangProgress.getReputation(gang)
		local start, goal = GangProgress.Levels[level], GangProgress.Levels[level + 1]
		local card = Panel.createCard({
			Name = "Level",
			Position = UDim2.fromOffset(PAGE_X, 66),
			Size = UDim2.fromOffset(PAGE_WIDTH - 10, 92),
		}, content)
		local function addText(text: string, y: number, size: number, options: { [string]: any })
			local label = Panel.createLabel({
				Text = text,
				Position = UDim2.fromOffset(16, y),
				Size = UDim2.new(1, -32, 0, size + 4),
				TextSize = size,
				TextXAlignment = LEFT,
			}, card)
			for name, value in options do
				(label :: any)[name] = value
			end
		end
		addText(`Level {level}`, 8, 24, { Font = Panel.BoldFont })
		addText(
			if goal
				then `{formatNumber(reputation)} / {formatNumber(goal)} reputation`
				else `{formatNumber(reputation)} reputation`,
			12,
			16,
			{ TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Panel.MutedColor }
		)
		addText(
			if goal
				then `Level {level + 1}: {GangCatalog.describeLevel(level + 1)}`
				else `The top level: {GangCatalog.describeLevel(level)}`,
			64,
			15,
			{ TextColor3 = Panel.MoneyColor }
		)
		local track = Panel.create("Frame", {
			Position = UDim2.fromOffset(16, 44),
			Size = UDim2.new(1, -32, 0, 12),
			BackgroundColor3 = DARK,
		}, card)
		local share = if goal then (reputation - start) / (goal - start) else 1
		local bar = Panel.create("Frame", {
			Size = UDim2.fromScale(share, 1),
			BackgroundColor3 = Panel.AccentColor,
		}, track)
		for _, frame in { track, bar } do
			Panel.create("UICorner", { CornerRadius = UDim.new(1, 0) }, frame)
		end
	end

	local function renderProgress(gang: GangRules.Gang, mine: GangRules.Member)
		addLevelCard(gang)
		local list = addList(224, 166)
		if GangRules.can(gang, mine.Rank, "ChangeLook") then
			Panel.createRow(list, 0, `{gang.Emblem} Your look`, "New ones come with levels", {
				{
					Text = "Change",
					OnPressed = function()
						show("Look")
					end,
				},
			})
		end
		local now = math.floor(workspace:GetServerTimeNow())
		for index, entry in GangProgress.Activities do
			local today = GangProgress.getToday(gang, entry.Id, now)
			local total = formatNumber(GangProgress.getTotal(gang, entry.Id))
			Panel.createRow(
				list,
				index,
				`{entry.Icon} {entry.Text}  +{entry.Reputation}`,
				`{today} of {entry.Daily} today  ·  {total} in all`,
				{}
			)
		end
		for index, achievement in GangProgress.Achievements do
			local total = GangProgress.getTotal(gang, achievement.Activity)
			local isDone = GangProgress.hasAchievement(gang, achievement)
			local icon = ""
			for _, entry in GangProgress.Activities do
				icon = if entry.Id == achievement.Activity then entry.Icon else icon
			end
			Panel.createRow(
				list,
				100 + index,
				`{if isDone then "🏅" else "🔒"} {achievement.Name}  +{achievement.Reputation}`,
				if isDone
					then `Done  ·  {icon} {formatNumber(achievement.Goal)}`
					else `{icon} {formatNumber(total)} of {formatNumber(achievement.Goal)}`,
				{}
			)
		end
	end

	local function addTabs(tabs: { { Page: Page, Text: string } })
		for index, tab in tabs do
			local isOpen = tab.Page == page
				or tab.Page == "Roster" and (page == "Invite" or page == "Person")
				or tab.Page == "Progress" and page == "Look"
			local button =
				Panel.createButton(tab.Text, UDim2.fromOffset(TAB_WIDTH, TAB_HEIGHT), content)
			button.Name = tab.Page
			button.Position = UDim2.fromOffset(12, 66 + (index - 1) * (TAB_HEIGHT + 8))
			if not isOpen then
				button.BackgroundColor3 = Panel.TileColor
			end
			button.Activated:Connect(function()
				show(tab.Page)
			end)
		end
	end

	local function addHeader(title: string, detail: string, emblem: Frame?)
		if emblem then
			emblem.Position = UDim2.fromOffset(12, 6)
		end
		for index, text in { title, detail } do
			Panel.createLabel({
				Text = text,
				Position = UDim2.fromOffset(
					if emblem then 66 else 16,
					if index == 1 then 5 else 30
				),
				Size = UDim2.fromOffset(500, if index == 1 then 26 else 20),
				TextSize = if index == 1 then 22 else 15,
				TextColor3 = if index == 1 then Panel.TextColor else Panel.MutedColor,
				Font = if index == 1 then Panel.BoldFont else Panel.Font,
				TextWrapped = false,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextXAlignment = LEFT,
			}, content)
		end
	end

	local function draw()
		local gang = view.Gang
		local mine = gang and GangRules.getMember(gang, me.UserId)
		if not gang or not mine then
			if page ~= "Invitations" then
				page = "Start"
			end
			addHeader("👥  Gang", "Start your own, or join one that invites you")
			addTabs({
				{ Page = "Start", Text = "Start" },
				{ Page = "Invitations", Text = `Invites ({#view.Invites})` },
			})
			if page == "Start" then
				renderStart()
			else
				renderInvitations()
			end
			return
		end
		local leader = ""
		for _, member in gang.Members do
			leader = if member.Rank == "Leader" then member.Name else leader
		end
		addHeader(
			gang.Name,
			`⭐ Level {GangProgress.getLevel(gang)}   👑 {leader}   👥 {GangRules.countMembers(
				gang
			)}/{GangRules.getMaxMembers(gang)}   💰 {formatMoney(gang.Funds)}   You: {mine.Rank}`,
			createEmblem(gang.Emblem, gang.Color, 44, content)
		)
		local tabs = {
			{ Page = "Roster" :: Page, Text = "Roster" },
			{ Page = "Money" :: Page, Text = "Money" },
			{ Page = "Headquarters" :: Page, Text = "HQ" },
			{ Page = "Territory" :: Page, Text = "Territory" },
			{ Page = "Raids" :: Page, Text = "Raids" },
			{ Page = "Progress" :: Page, Text = "Progress" },
		}
		if
			page == "Start"
			or page == "Invitations"
			or page == "Look" and not GangRules.can(gang, mine.Rank, "ChangeLook")
			or page == "Invite" and not GangRules.can(gang, mine.Rank, "Invite")
		then
			page = "Roster"
		end
		addTabs(tabs)
		if page == "Roster" then
			renderRoster(gang, mine)
		elseif page == "Person" then
			renderPerson(gang, mine)
		elseif page == "Invite" then
			renderInvite(gang)
		elseif page == "Headquarters" then
			renderHeadquarters(gang, mine)
		elseif page == "Territory" then
			renderTerritory(gang)
		elseif page == "Raids" then
			renderRaids(gang, mine)
		elseif page == "Money" then
			renderMoney(gang, mine)
		elseif page == "Progress" then
			renderProgress(gang, mine)
		else
			renderLook(gang)
		end
	end

	function render()
		local selected = GuiService.SelectedObject
		local isInside = selected ~= nil and selected:IsDescendantOf(content)
		local oldList = content:FindFirstChildOfClass("ScrollingFrame")
		local scroll = if oldList and drawnPage == page
			then oldList.CanvasPosition
			else Vector2.zero
		content:ClearAllChildren()
		draw()
		drawnPage = page
		local newList = content:FindFirstChildOfClass("ScrollingFrame")
		if newList then
			newList.CanvasPosition = scroll
		end
		if selected and isInside then
			-- A controller stays on the same button, or goes back to the tabs.
			GuiService.SelectedObject = (
				content:FindFirstChild(selected.Name, true) or content:FindFirstChild(page)
			) :: GuiObject?
		end
	end

	GangClientService:ObserveChanged(function()
		view = GangClientService:GetView()
		if panel:IsOpen() then
			render()
		end
	end)
	RaidClientService:ObserveRivals(function()
		if page == "Raids" and panel:IsOpen() then
			render()
		end
	end)
	RaidClientService:ObserveRaid(function()
		if page == "Raids" and panel:IsOpen() then
			RaidClientService:RequestRivals()
		end
	end)
	TerritoryClientService:ObserveHolders(function()
		if page == "Territory" and panel:IsOpen() then
			render()
		end
	end)
	GangClientService:ObserveOpened(function(newPage, position, distance)
		if newPage == "Headquarters" then
			page = newPage
			render()
			panel:Open(nil, { Position = position, Distance = distance })
		end
	end)
	PhoneClientService:AddApp({
		Name = "Gang",
		Icon = "👥",
		Order = 3.9,
		OnPressed = function()
			page = if #view.Invites > 0 then "Invitations" else "Roster"
			render()
			panel:Open()
		end,
	})
end

function Module:Init()
	task.spawn(buildAsync)
	task.spawn(GangStashPanel.buildAsync)
end

return Module

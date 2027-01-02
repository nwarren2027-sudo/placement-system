--!strict

const GuiService = game:GetService("GuiService")
const Players = game:GetService("Players")

const GangCatalog = require("./GangCatalog")
const GangClientService = require("../SystemPackage/GangClientService")
const GangRules = require("../SystemPackage/GangRules")
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PhoneClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/PhoneClientService"
)
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

const PANEL_SIZE = Vector2.new(660, 400)
const TAB_WIDTH, TAB_HEIGHT = 150, 48
const PAGE_X, PAGE_WIDTH = 176, 472
const ROW_HEIGHT = 46
const TILE, EMBLEM_WIDTH = 50, 70
const LEFT = Enum.TextXAlignment.Left
const DARK = Color3.fromRGB(8, 24, 28)

type Page = "Roster" | "Money" | "Look" | "Start" | "Invitations" | "Invite" | "Person"

local Module = {}

local me = Players.LocalPlayer
local page = "Roster" :: Page
-- Who the Person page is about.
local personId = 0
local look = { Emblem = GangCatalog.Emblems[1], Color = GangCatalog.Colors[1].Id }
-- Kept here, because every change draws the page again.
local typedName, typedAmount = "", ""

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

	local function show(newPage: Page)
		page = newPage
		render()
	end

	local function addList(height: number): ScrollingFrame
		local list = Panel.createList(
			UDim2.fromOffset(PAGE_X, 66),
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

	-- Two rows of emblems and one of colors.
	local function addLookPicker(y: number, onPicked: () -> ())
		for index, emblem in GangCatalog.Emblems do
			local column, row = (index - 1) % 6, (index - 1) // 6
			local button = Panel.createButton(emblem, UDim2.fromOffset(EMBLEM_WIDTH, TILE), content)
			button.Name = emblem
			button.Position =
				UDim2.fromOffset(PAGE_X + column * (EMBLEM_WIDTH + 8), y + row * (TILE + 8))
			button.TextSize = 28
			button.BackgroundColor3 = if look.Emblem == emblem
				then Panel.SelectedColor
				else Panel.TileColor
			button.Activated:Connect(function()
				look.Emblem = emblem
				onPicked()
			end)
		end
		for index, entry in GangCatalog.Colors do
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
					PAGE_X + (index - 1) * (TILE + 8),
					y + 2 * (TILE + 8) + 4
				),
			}, content)
			Panel.create("UICorner", { CornerRadius = UDim.new(0, 6) }, button)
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
		addLookPicker(128, render)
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
		if GangRules.can(mine.Rank, "Invite") then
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
				if isHandOver
					then "Hands the gang to them"
					elseif index == 3 then "Invites, removes, and takes money out"
					elseif index == 2 then "Invites people"
					else "Puts money in",
				{
					{
						Text = if isHandOver then "Hand over" else "Choose",
						IsQuiet = isHandOver,
						OnPressed = function()
							local button =
								list:FindFirstChild(`{-index}Hand over`, true) :: TextButton?
							local function choose()
								GangClientService:Request("SetRank", personId, rank)
								show("Roster")
							end
							if button then
								Panel.confirm(button, "Sure?", choose)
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
		local canWithdraw = GangRules.can(mine.Rank, "Withdraw")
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
				then "Everyone can put money in. Underbosses and the leader can take it out."
				else "Only underbosses and the leader can take money out.",
			Position = UDim2.fromOffset(PAGE_X, 296),
			Size = UDim2.fromOffset(PAGE_WIDTH - 10, 44),
			TextColor3 = Panel.MutedColor,
			TextXAlignment = LEFT,
		}, content)
	end

	local function renderLook(gang: GangRules.Gang)
		look.Emblem, look.Color = gang.Emblem, gang.Color
		addLookPicker(66, function()
			GangClientService:Request("SetLook", look.Emblem, look.Color)
		end)
	end

	local function addTabs(tabs: { { Page: Page, Text: string } })
		for index, tab in tabs do
			local isOpen = tab.Page == page
				or tab.Page == "Roster" and (page == "Invite" or page == "Person")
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
			`👑 {leader}   👥 {GangRules.countMembers(gang)}/{GangRules.MaxMembers}   You: {mine.Rank}`,
			createEmblem(gang.Emblem, gang.Color, 44, content)
		)
		local tabs = {
			{ Page = "Roster" :: Page, Text = "Roster" },
			{ Page = "Money" :: Page, Text = "Money" },
		}
		local canChangeLook = GangRules.can(mine.Rank, "ChangeLook")
		if canChangeLook then
			table.insert(tabs, { Page = "Look" :: Page, Text = "Look" })
		end
		if
			page == "Start"
			or page == "Invitations"
			or page == "Look" and not canChangeLook
			or page == "Invite" and not GangRules.can(mine.Rank, "Invite")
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
		elseif page == "Money" then
			renderMoney(gang, mine)
		else
			renderLook(gang)
		end
	end

	function render()
		local selected = GuiService.SelectedObject
		local isInside = selected ~= nil and selected:IsDescendantOf(content)
		content:ClearAllChildren()
		draw()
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
end

return Module

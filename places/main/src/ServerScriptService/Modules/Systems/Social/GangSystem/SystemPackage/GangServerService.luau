--!strict

--[[
	Gangs that outlive any one server. What is saved with the gang is the truth, and a
	player's own save only says which gang to look at. Money moves in two steps that are
	each saved, so a crash in between can't make or lose any: see settleAsync.
]]

const HttpService = game:GetService("HttpService")
const Players = game:GetService("Players")

const GangNetwork = require("./GangNetwork")
const GangRules = require("./GangRules")
const GangStore = require("./GangStore")
const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

type Gang = GangRules.Gang
type Invite = GangRules.Invite & { ExpiresAt: number }
-- Amount is below zero for money taken out.
type Transfer = { Id: string, GangId: string, Amount: number }
-- The part of a player's save that belongs here.
export type Record = { Id: string, Transfer: Transfer? }
export type Config = {
	Price: number,
	-- The player's saved record, or nil while it can't be changed.
	GetRecord: (player: Player) -> Record?,
	Charge: (player: Player, amount: number, text: string) -> (boolean, string?),
	Grant: (player: Player, amount: number, text: string) -> boolean,
	IsLook: (emblem: string, color: string) -> boolean,
	-- Whether everyone may see the text. Nil when that can't be found out.
	IsNameFineAsync: (player: Player, name: string) -> boolean?,
	Notify: (player: Player, message: string) -> (),
	-- After anything about the player's gang changes, and once they join the game.
	OnChanged: (player: Player, gang: Gang?) -> (),
	Save: (player: Player) -> (),
	-- Returns whether the save got through.
	SaveAsync: (player: Player) -> boolean,
}

const MIN_NAME, MAX_NAME = 3, 20
const INVITE_SECONDS = 120
const CHECK_SECONDS = 60
const MAX_AMOUNT = 1e9
const BUSY = "One moment. Your last change is still being saved."
const SLOW_MONEY = "The save service is slow. The money will arrive in a minute."
const NO_ANSWER = "Roblox's save service isn't answering. Try again in a minute."

local Module = {}

local config = nil :: Config?
local gangs = {} :: { [string]: Gang? }
-- Everyone here whose save has loaded.
local players = {} :: { [Player]: boolean? }
local invites = {} :: { [Player]: { Invite }? }
local isBusy = {} :: { [Player]: boolean? }
local limiter = RateLimiter.new(5)

local function getConfig(): Config
	if not config then
		error("GangServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
end

local function getGangKey(gangId: string): string
	return `Gang/{gangId}`
end

-- "Bay Kings" and "baykings" are the same name.
local function getNameKey(name: string): string
	return `Name/{string.lower((string.gsub(name, "%s", "")))}`
end

-- The player's gang as last seen, or nil when they have none.
function Module:GetGang(player: Player): Gang?
	local record = getConfig().GetRecord(player)
	local gang = record and gangs[record.Id]
	return if gang and GangRules.getMember(gang, player.UserId) then gang else nil
end

local function getInvites(player: Player): { Invite }
	local list = {} :: { Invite }
	local old: { Invite } = invites[player] or list
	for _, invite in old do
		if os.clock() < invite.ExpiresAt then
			table.insert(list, invite)
		end
	end
	invites[player] = list
	return list
end

local function send(player: Player)
	local gang = Module:GetGang(player)
	local view: GangRules.View = { Gang = gang, Invites = if gang then {} else getInvites(player) }
	GangNetwork.Changed:FireClient(player, view)
	getConfig().OnChanged(player, gang)
end

-- Takes in a newer version of a gang, and tells everyone it concerns on this server.
local function accept(gang: Gang)
	local known = gangs[gang.Id]
	if known and known.Version > gang.Version then
		return
	end
	gangs[gang.Id] = gang
	local isNeeded = false
	for player in players do
		local record = getConfig().GetRecord(player)
		if not record or record.Id ~= gang.Id then
			continue
		end
		if GangRules.getMember(gang, player.UserId) then
			isNeeded = true
		elseif not isBusy[player] then
			record.Id = ""
			getConfig().Notify(player, `👥 You're no longer in {gang.Name}.`)
		end
		send(player)
	end
	if not isNeeded then
		gangs[gang.Id] = nil
	end
end

local function refreshAsync(gangId: string)
	local isDone, gang = GangStore.readAsync(getGangKey(gangId))
	if not isDone then
		return
	elseif gang then
		accept(gang)
		return
	end
	-- Starting it never finished, so nobody can be left pointing at it.
	for player in players do
		local record = getConfig().GetRecord(player)
		if record and record.Id == gangId and not isBusy[player] then
			record.Id = ""
		end
	end
end

--[[
	Changes a saved gang. Returns the gang as it is then, or nil and why not. hasAnswer is
	false when nobody can tell whether it was saved.
]]
local function changeAsync(
	gangId: string,
	change: (gang: Gang) -> (Gang?, string?)
): (Gang?, string?, boolean)
	local changed, problem = nil :: Gang?, nil :: string?
	local hasAnswer = GangStore.updateAsync(getGangKey(gangId), function(old)
		if not old then
			changed, problem = nil, "That gang is gone."
			return nil
		end
		changed, problem = change(old)
		return changed
	end)
	if not hasAnswer then
		return nil, NO_ANSWER, false
	end
	if changed then
		accept(changed)
		task.spawn(GangStore.announceAsync, gangId)
	end
	return changed, problem, true
end

--[[
	Finishes the transfer in the player's save. The gang remembers each member's last one, so
	this can run again after a crash or a failed try. The player's save has to hold the
	transfer first, or a crash could undo only their half. A deposit was paid for before this, and
	comes back if the gang won't take it. Money taken out arrives only after this.
]]
local function settleAsync(player: Player): string?
	local record = getConfig().GetRecord(player)
	local transfer = record and record.Transfer
	if not transfer then
		return nil
	end
	if not getConfig().SaveAsync(player) then
		return SLOW_MONEY
	end
	local changed, problem, hasAnswer = changeAsync(transfer.GangId, function(gang)
		return GangRules.transfer(gang, transfer.Id, player.UserId, transfer.Amount)
	end)
	if not hasAnswer then
		return SLOW_MONEY
	end
	record = getConfig().GetRecord(player)
	-- Their next server does the rest if they left.
	if not record or not record.Transfer or record.Transfer.Id ~= transfer.Id then
		return nil
	end
	local amount = math.abs(transfer.Amount)
	local isPayout = (changed ~= nil) == (transfer.Amount < 0)
	if isPayout and not getConfig().Grant(player, amount, "Gang funds") then
		return "You can't carry that much cash. Make some room, and it will arrive."
	end
	record.Transfer = nil
	getConfig().Save(player)
	return problem
end

local function transferAsync(player: Player, amount: unknown, sign: number): string?
	local record, gang = getConfig().GetRecord(player), Module:GetGang(player)
	if not record or not gang then
		return nil
	elseif typeof(amount) ~= "number" or not (amount >= 1 and amount <= MAX_AMOUNT) then
		return "Enter a whole amount of $1 or more."
	elseif amount % 1 ~= 0 then
		return "Enter a whole amount of $1 or more."
	elseif record.Transfer then
		return settleAsync(player) or BUSY
	end
	if sign > 0 then
		local isPaid, problem = getConfig().Charge(player, amount, `Paid into {gang.Name}`)
		if not isPaid then
			return problem
		end
	end
	record.Transfer = {
		Id = HttpService:GenerateGUID(false),
		GangId = gang.Id,
		Amount = amount * sign,
	}
	return settleAsync(player)
		or (
			if sign > 0
				then `👥 You put {formatMoney(amount)} into the gang's funds.`
				else `👥 You took {formatMoney(amount)} out of the gang's funds.`
		)
end

-- Returns the name as it will be shown, or nil and what is wrong with it.
local function checkNameAsync(player: Player, name: unknown): (string?, string?)
	if typeof(name) ~= "string" or #name > 100 then
		return nil, nil
	end
	local clean = string.gsub(string.match(name, "^%s*(.-)%s*$") or "", "%s+", " ")
	if #clean < MIN_NAME or #clean > MAX_NAME then
		return nil, `A name has {MIN_NAME} to {MAX_NAME} letters.`
	elseif string.find(clean, "[^%w ]") then
		return nil, "Use only letters, numbers, and spaces."
	end
	local isFine = getConfig().IsNameFineAsync(player, clean)
	if isFine == nil then
		return nil, "The name couldn't be checked. Try again in a minute."
	elseif not isFine then
		return nil, "That name isn't allowed. Try another."
	end
	return clean, nil
end

local function createAsync(player: Player, name: unknown, emblem: unknown, color: unknown): string?
	local settings = getConfig()
	if
		typeof(emblem) ~= "string"
		or typeof(color) ~= "string"
		or not settings.IsLook(emblem, color)
		or (settings.GetRecord(player) or { Id = "?" }).Id ~= ""
	then
		return nil
	end
	local clean, nameProblem = checkNameAsync(player, name)
	if not clean then
		return nameProblem
	end
	local isPaid, payProblem = settings.Charge(player, settings.Price, `Started {clean}`)
	if not isPaid then
		return payProblem
	end
	local gangId = HttpService:GenerateGUID(false)
	local isMine = false
	local hasAnswer = GangStore.updateAsync(getNameKey(clean), function(old)
		isMine = old == nil or old == gangId
		return if isMine then gangId else nil
	end)
	local record = settings.GetRecord(player)
	if hasAnswer and isMine and record then
		-- Before it is saved, so a founder who leaves right now still has it later.
		record.Id = gangId
		local gang = GangRules.join(
			GangRules.create(gangId, clean, emblem, color),
			player.UserId,
			player.DisplayName
		) :: Gang
		local isSaved = GangStore.updateAsync(getGangKey(gangId), function()
			return gang
		end)
		if isSaved then
			invites[player] = nil
			accept(gang)
			settings.Save(player)
			return `👥 {clean} is yours!`
		end
		record.Id = ""
		GangStore.removeAsync(getNameKey(clean))
	end
	settings.Grant(player, settings.Price, "Gang not started")
	return if hasAnswer and not isMine then "Another gang has that name." else NO_ANSWER
end

local function invite(player: Player, target: unknown): string?
	local gang = Module:GetGang(player)
	local member = gang and GangRules.getMember(gang, player.UserId)
	if not gang or not member or typeof(target) ~= "Instance" or not target:IsA("Player") then
		return nil
	elseif not GangRules.can(member.Rank, "Invite") then
		return "Your rank can't invite people."
	elseif GangRules.countMembers(gang) >= GangRules.MaxMembers then
		return "Your gang is full."
	end
	local record = getConfig().GetRecord(target)
	if not record or record.Id ~= "" then
		return `{target.DisplayName} is in a gang already.`
	end
	local list = getInvites(target)
	for _, other in list do
		if other.GangId == gang.Id then
			return `{target.DisplayName} has your invitation already.`
		end
	end
	table.insert(list, {
		GangId = gang.Id,
		GangName = gang.Name,
		Emblem = gang.Emblem,
		Color = gang.Color,
		From = player.DisplayName,
		ExpiresAt = os.clock() + INVITE_SECONDS,
	})
	send(target)
	getConfig().Notify(
		target,
		`👥 {player.DisplayName} invites you to {gang.Name}. Open Gang on your phone.`
	)
	return `👥 {target.DisplayName} got your invitation.`
end

local function joinAsync(player: Player, gangId: unknown): string?
	local isInvited = false
	for _, entry in getInvites(player) do
		isInvited = isInvited or entry.GangId == gangId
	end
	local record = getConfig().GetRecord(player)
	if not isInvited or not record or record.Id ~= "" or typeof(gangId) ~= "string" then
		return "That invitation is over."
	end
	local gang, problem = changeAsync(gangId, function(old)
		return GangRules.join(old, player.UserId, player.DisplayName)
	end)
	record = getConfig().GetRecord(player)
	if not gang or not record then
		return problem
	end
	record.Id = gangId
	invites[player] = nil
	accept(gang)
	getConfig().Save(player)
	return `👥 Welcome to {gang.Name}!`
end

local function decline(player: Player, gangId: unknown)
	local list = getInvites(player)
	for index, entry in list do
		if entry.GangId == gangId then
			table.remove(list, index)
			break
		end
	end
	send(player)
end

local function leaveAsync(player: Player): string?
	local record, gang = getConfig().GetRecord(player), Module:GetGang(player)
	if not record or not gang then
		return nil
	elseif record.Transfer then
		return settleAsync(player) or BUSY
	end
	local changed, problem = changeAsync(gang.Id, function(old)
		return GangRules.leave(old, player.UserId)
	end)
	record = getConfig().GetRecord(player)
	if not changed or not record then
		return problem
	end
	if changed.IsGone then
		GangStore.removeAsync(getNameKey(changed.Name))
	end
	record.Id = ""
	send(player)
	getConfig().Save(player)
	return `👥 You left {changed.Name}.`
end

-- For changes that only need the gang itself.
local function manageAsync(player: Player, change: (gang: Gang) -> (Gang?, string?)): string?
	local gang = Module:GetGang(player)
	if not gang then
		return nil
	end
	local _, problem = changeAsync(gang.Id, change)
	return problem
end

const ACTIONS = {
	Create = createAsync,
	Invite = invite,
	Join = joinAsync,
	Leave = leaveAsync,
	Deposit = function(player: Player, amount: unknown): string?
		return transferAsync(player, amount, 1)
	end,
	Withdraw = function(player: Player, amount: unknown): string?
		return transferAsync(player, amount, -1)
	end,
	Remove = function(player: Player, userId: unknown): string?
		if typeof(userId) ~= "number" then
			return nil
		end
		return manageAsync(player, function(gang)
			return GangRules.remove(gang, player.UserId, userId)
		end)
	end,
	SetRank = function(player: Player, userId: unknown, rank: unknown): string?
		if typeof(userId) ~= "number" or not table.find(GangRules.Ranks, rank :: any) then
			return nil
		end
		return manageAsync(player, function(gang)
			return GangRules.setRank(gang, player.UserId, userId, rank :: GangRules.Rank)
		end)
	end,
	SetLook = function(player: Player, emblem: unknown, color: unknown): string?
		if
			typeof(emblem) ~= "string"
			or typeof(color) ~= "string"
			or not getConfig().IsLook(emblem, color)
		then
			return nil
		end
		return manageAsync(player, function(gang)
			return GangRules.setLook(gang, player.UserId, emblem, color)
		end)
	end,
} :: { [string]: ((player: Player, ...unknown) -> string?)? }

--[[
	Handles one request from a client. Nothing in it is trusted. Yields until it is saved.
]]
function Module:HandleRequestAsync(
	player: Player,
	action: unknown,
	first: unknown,
	second: unknown,
	third: unknown
)
	if not limiter:Allow(player) or typeof(action) ~= "string" then
		return
	end
	if action == "Decline" then
		decline(player, first)
		return
	end
	local run = ACTIONS[action]
	if not run then
		return
	elseif isBusy[player] then
		getConfig().Notify(player, BUSY)
		return
	end
	isBusy[player] = true
	local isDone, message = pcall(run, player, first, second, third)
	isBusy[player] = nil
	if not isDone then
		warn(`[Gang] {action} failed: {message}`)
	elseif message then
		getConfig().Notify(player, message)
	end
	send(player)
end

-- Looks up the gang of a player whose save just loaded, and finishes what was under way.
function Module:LoadAsync(player: Player)
	local record = getConfig().GetRecord(player)
	if not record then
		return
	end
	players[player] = true
	if record.Transfer then
		settleAsync(player)
	end
	if record.Id ~= "" then
		refreshAsync(record.Id)
	end
	send(player)
end

-- Catches what other servers changed, and money that couldn't be moved before.
local function checkAllAsync()
	local isChecked = {} :: { [string]: boolean? }
	for player in table.clone(players) do
		local record = getConfig().GetRecord(player)
		if not record then
			continue
		end
		if record.Transfer and not isBusy[player] then
			isBusy[player] = true
			settleAsync(player)
			isBusy[player] = nil
		end
		if record.Id ~= "" and not isBusy[player] and not isChecked[record.Id] then
			isChecked[record.Id] = true
			refreshAsync(record.Id)
		end
	end
end

function Module:Start()
	GangNetwork.Request.OnServerEvent:Connect(function(player, action, first, second, third)
		Module:HandleRequestAsync(player, action, first, second, third)
	end)
	Players.PlayerRemoving:Connect(function(player)
		players[player], invites[player], isBusy[player] = nil, nil, nil
	end)
	task.spawn(function()
		GangStore.observeAsync(function(gangId)
			if gangs[gangId] then
				refreshAsync(gangId)
			end
		end)
		while true do
			task.wait(CHECK_SECONDS)
			checkAllAsync()
		end
	end)
end

return Module

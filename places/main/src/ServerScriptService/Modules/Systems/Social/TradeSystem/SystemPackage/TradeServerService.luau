--!strict

--[[
	Trades between two players who stand near each other. Both mark themselves ready,
	then both confirm. Any change to an offer undoes that, and an answer only counts for
	the version of the trade the player saw, so nothing can be swapped at the last moment.
]]

const Players = game:GetService("Players")

const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")
const TradeNetwork = require("./TradeNetwork")
const TradeTypes = require("./TradeTypes")

type Side = TradeTypes.Side
type Trade = { Players: { Player }, Sides: { [Player]: Side }, Version: number }
export type Config = {
	GetCash: (player: Player) -> number,
	GetCount: (player: Player, itemId: string) -> number,
	-- Swaps both offers, all or nothing.
	Exchange: (
		first: Player,
		firstOffer: TradeTypes.Offer,
		second: Player,
		secondOffer: TradeTypes.Offer
	) -> (boolean, string?),
	Notify: (player: Player, message: string) -> (),
}

const LEAVE_DISTANCE = 24
const ASK_SECONDS = 30
const CHECK_SECONDS = 0.5

local Module = {}

local config = nil :: Config?
local trades = {} :: { [Player]: Trade? }
-- By who was asked, then by who asked. When each runs out.
local asks = {} :: { [Player]: { [Player]: number? }? }
local limiter = RateLimiter.new(15)

local function getConfig(): Config
	if not config then
		error("TradeServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
end

local function getOther(trade: Trade, player: Player): Player
	return if trade.Players[1] == player then trade.Players[2] else trade.Players[1]
end

local function send(trade: Trade)
	for _, player in trade.Players do
		local other = getOther(trade, player)
		local view: TradeTypes.View = {
			OtherName = other.DisplayName,
			Version = trade.Version,
			Mine = trade.Sides[player],
			Theirs = trade.Sides[other],
		}
		TradeNetwork.Changed:FireClient(player, view)
	end
end

local function close(trade: Trade, message: string)
	for _, player in trade.Players do
		trades[player] = nil
		TradeNetwork.Changed:FireClient(player, nil)
		getConfig().Notify(player, message)
	end
end

local function createSide(): Side
	return { Offer = { Cash = 0, Items = {} }, IsReady = false, IsConfirmed = false }
end

local function areNear(first: Player, second: Player, distance: number): boolean
	return Reach.isNear(first, Reach.getPosition(second), distance)
end

-- Asks another player to trade, or starts when they asked first.
function Module:Ask(from: Player, to: Player): string?
	if from == to then
		return nil
	end
	if trades[from] or trades[to] then
		return `{if trades[from] then "You're" else `{to.DisplayName} is`} already trading.`
	end
	if not areNear(from, to, TradeTypes.AskDistance) then
		return "Stand closer to them to trade."
	end
	local now = os.clock()
	local askedMe = asks[from]
	local theirAsk = askedMe and askedMe[to]
	if theirAsk and theirAsk > now then
		asks[from] = nil
		asks[to] = nil
		local trade: Trade = {
			Players = { from, to },
			Sides = { [from] = createSide(), [to] = createSide() },
			Version = 1,
		}
		trades[from], trades[to] = trade, trade
		send(trade)
		return nil
	end
	local waiting = asks[to] or {}
	asks[to] = waiting
	if waiting[from] and waiting[from] > now then
		return `{to.DisplayName} hasn't answered yet.`
	end
	waiting[from] = now + ASK_SECONDS
	TradeNetwork.Asked:FireClient(to, from)
	getConfig().Notify(to, `🤝 {from.DisplayName} wants to trade. Open Trade on your phone.`)
	return `You asked {to.DisplayName} to trade.`
end

local function parseItems(player: Player, items: unknown): { [string]: number }?
	if typeof(items) ~= "table" then
		return nil
	end
	local parsed, kinds = {}, 0
	for id, amount in items :: { [unknown]: unknown } do
		kinds += 1
		if
			kinds > TradeTypes.MaxKinds
			or typeof(id) ~= "string"
			or typeof(amount) ~= "number"
			or amount % 1 ~= 0
			or amount < 1
			or amount > getConfig().GetCount(player, id)
		then
			return nil
		end
		parsed[id] = amount
	end
	return parsed
end

function Module:SetOffer(player: Player, cash: unknown, items: unknown)
	local trade = trades[player]
	local parsed = parseItems(player, items)
	if
		not trade
		or not parsed
		or typeof(cash) ~= "number"
		or cash % 1 ~= 0
		or cash < 0
		or cash > getConfig().GetCash(player)
	then
		-- Their screen showed something they can't offer, so it gets the real one again.
		if trade then
			send(trade)
		end
		return
	end
	trade.Sides[player].Offer = { Cash = cash, Items = parsed }
	trade.Version += 1
	for _, side in trade.Sides do
		side.IsReady, side.IsConfirmed = false, false
	end
	send(trade)
end

function Module:SetReady(player: Player, version: unknown, isReady: boolean)
	local trade = trades[player]
	if not trade or trade.Version ~= version then
		return
	end
	trade.Sides[player].IsReady = isReady
	for _, side in trade.Sides do
		side.IsConfirmed = false
	end
	send(trade)
end

-- Agrees to the trade. It happens once both have.
function Module:Confirm(player: Player, version: unknown)
	local trade = trades[player]
	if not trade or trade.Version ~= version then
		return
	end
	local first, second = trade.Players[1], trade.Players[2]
	local firstSide, secondSide = trade.Sides[first], trade.Sides[second]
	if not firstSide.IsReady or not secondSide.IsReady then
		return
	end
	trade.Sides[player].IsConfirmed = true
	if not firstSide.IsConfirmed or not secondSide.IsConfirmed then
		send(trade)
		return
	end
	local isDone, problem = getConfig().Exchange(first, firstSide.Offer, second, secondSide.Offer)
	close(trade, if isDone then "🤝 The trade is done." else problem or "The trade didn't work.")
end

function Module:Cancel(player: Player)
	local trade = trades[player]
	if trade then
		close(trade, `{player.DisplayName} stopped the trade.`)
	end
end

--[[
	Handles one request from a client. Nothing in it is trusted.
]]
function Module:HandleRequest(player: Player, action: unknown, value: unknown, items: unknown)
	if not limiter:Allow(player) then
		return
	end
	if action == "Ask" and typeof(value) == "Instance" and value:IsA("Player") then
		local message = Module:Ask(player, value)
		if message then
			getConfig().Notify(player, message)
		end
	elseif action == "Offer" then
		Module:SetOffer(player, value, items)
	elseif action == "Ready" or action == "Unready" then
		Module:SetReady(player, value, action == "Ready")
	elseif action == "Confirm" then
		Module:Confirm(player, value)
	elseif action == "Cancel" then
		Module:Cancel(player)
	end
end

-- Ends the trades of players who walked away from each other or died.
function Module:CheckDistances()
	for player, trade in table.clone(trades) :: { [Player]: Trade } do
		if trade.Players[1] == player and not areNear(player, trade.Players[2], LEAVE_DISTANCE) then
			close(trade, "The trade stopped because you're too far apart.")
		end
	end
end

function Module:Release(player: Player)
	Module:Cancel(player)
	asks[player] = nil
	for _, waiting in asks :: { [Player]: { [Player]: number? } } do
		waiting[player] = nil
	end
end

function Module:Start()
	TradeNetwork.Request.OnServerEvent:Connect(function(player, action, value, items)
		Module:HandleRequest(player, action, value, items)
	end)
	Players.PlayerRemoving:Connect(function(player)
		Module:Release(player)
	end)
	task.spawn(function()
		while true do
			task.wait(CHECK_SECONDS)
			Module:CheckDistances()
		end
	end)
end

return Module

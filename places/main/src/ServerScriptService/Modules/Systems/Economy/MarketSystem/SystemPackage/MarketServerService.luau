--!strict

--[[
	Contacts who deal in made-up goods. Prices change every few minutes and differ
	between contacts, and each only takes so many. Dealing adds heat, and the more heat
	a player has, the more often a sale is a trap that costs them the goods.
]]

const Players = game:GetService("Players")

const MarketNetwork = require("./MarketNetwork")
const MarketTypes = require("./MarketTypes")
const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")

-- Limit is how many a contact deals in per player until prices change.
export type Good = { Price: number, Limit: number }
-- Bonus is added to the share of the usual price that the contact pays.
export type Contact = { Name: string, Sells: { string }, Bonus: number?, [string]: any }
export type State = {
	HeatUntil: number,
	NextPickupAt: number,
	Period: number,
	Deals: { [string]: number },
}
export type Offense = "Sale" | "Trap" | "Pickup"
export type Config = {
	Goods: { [string]: Good? },
	Contacts: { [string]: Contact? },
	-- What a pickup can hold, by item.
	Stashes: { { [string]: number } },
	-- The player's saved state, or nil while it can't be changed.
	GetState: (player: Player) -> State?,
	-- Charges the player and calls deliver, both or neither.
	Purchase: (
		player: Player,
		price: number,
		text: string,
		deliver: () -> (boolean, string?)
	) -> (boolean, string?),
	Grant: (player: Player, amount: number, text: string) -> boolean,
	AddItem: (player: Player, id: string, amount: number) -> (boolean, string?),
	RemoveItem: (player: Player, id: string, amount: number) -> (boolean, string?),
	-- Sends the player out. onFinished runs once if they find everything. Returns why not.
	StartPickup: (player: Player, from: Vector3, onFinished: () -> boolean) -> string?,
	Notify: (player: Player, message: string) -> (),
	OnChanged: (player: Player) -> (),
	-- A number from 0 up to 1.
	Roll: () -> number,
}

const PERIOD_SECONDS = 600
const PICKUP_SECONDS = 600
const CONTACT_DISTANCE = 14
-- Shares of the usual price. A contact never buys what they sell, so goods have to travel.
const SELLING, BUYING = NumberRange.new(0.75, 0.95), NumberRange.new(1.05, 1.5)
const MAX_HEAT = 100
-- How long one point of heat takes to cool.
const HEAT_SECONDS = 6
const HEAT_VALUE = 100
const PICKUP_HEAT = 10
-- The chance of a trap at full heat.
const MAX_RISK = 0.3
-- What a contact pays for stash goods that don't fit in the bag.
const SPILL_SHARE = 0.5

local Module = {}

local config = nil :: Config?
local visits = {} :: { [Player]: { ContactId: string, Position: Vector3 }? }
local limiter = RateLimiter.new(10)
local listeners = {} :: { (player: Player, offense: Offense, value: number) -> () }

local function getConfig(): Config
	if not config then
		error("MarketServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
end

-- For the law: runs the listener with each offense and what the goods were worth.
function Module:ObserveOffense(listener: (player: Player, offense: Offense, value: number) -> ())
	table.insert(listeners, listener)
end

local function report(player: Player, offense: Offense, value: number)
	for _, listener in listeners do
		listener(player, offense, value)
	end
end

local function getPeriod(): number
	return os.time() // PERIOD_SECONDS
end

-- The same for everyone until the period is over, on every server.
local function getPrice(contactId: string, itemId: string): number?
	local good, contact = getConfig().Goods[itemId], getConfig().Contacts[contactId]
	if not good or not contact then
		return nil
	end
	local seed = getPeriod()
	for _, code in { string.byte(contactId .. itemId, 1, -1) } do
		seed = (seed * 31 + code) % 2 ^ 31
	end
	local isSelling = table.find(contact.Sells, itemId) ~= nil
	local range = if isSelling then SELLING else BUYING
	local share = Random.new(seed):NextNumber(range.Min, range.Max)
	local bonus = if isSelling then 0 else contact.Bonus or 0
	return math.round(good.Price * (share + bonus))
end

local function getHeat(state: State): number
	return math.clamp(math.ceil((state.HeatUntil - os.time()) / HEAT_SECONDS), 0, MAX_HEAT)
end

local function setHeat(state: State, heat: number)
	state.HeatUntil = os.time() + math.clamp(heat, 0, MAX_HEAT) * HEAT_SECONDS
end

-- How noticed the player is, from 0 to 100.
function Module:GetHeat(player: Player): number
	local state = getConfig().GetState(player)
	return if state then getHeat(state) else 0
end

local function getLeft(state: State, contactId: string, itemId: string): number
	local good = getConfig().Goods[itemId] :: Good
	local isNow = state.Period == getPeriod()
	local dealt = if isNow then state.Deals[`{contactId}/{itemId}`] or 0 else 0
	return math.max(0, good.Limit - dealt)
end

local function addDeal(state: State, contactId: string, itemId: string, amount: number)
	if state.Period ~= getPeriod() then
		state.Period = getPeriod()
		state.Deals = {}
	end
	local key = `{contactId}/{itemId}`
	state.Deals[key] = (state.Deals[key] or 0) + amount
end

local function createView(state: State, contactId: string): MarketTypes.View
	local contact = getConfig().Contacts[contactId] :: Contact
	local heat = getHeat(state)
	local view: MarketTypes.View = {
		ContactId = contactId,
		Heat = heat,
		Risk = heat / MAX_HEAT * MAX_RISK,
		NewPricesAt = (getPeriod() + 1) * PERIOD_SECONDS,
		NextPickupAt = state.NextPickupAt,
		Selling = {},
		Buying = {},
	}
	for itemId in getConfig().Goods :: { [string]: Good } do
		local isSelling = table.find(contact.Sells, itemId) ~= nil
		table.insert(if isSelling then view.Selling else view.Buying, {
			Id = itemId,
			Price = getPrice(contactId, itemId) :: number,
			Left = getLeft(state, contactId, itemId),
		})
	end
	return view
end

-- Lets the player deal with this contact while they stay near.
function Module:Open(player: Player, contactId: string, position: Vector3)
	local state = getConfig().GetState(player)
	if state and getConfig().Contacts[contactId] then
		visits[player] = { ContactId = contactId, Position = position }
		MarketNetwork.Opened:FireClient(
			player,
			createView(state, contactId),
			position,
			CONTACT_DISTANCE
		)
	end
end

-- The price a deal goes through at, or nil and why it can't.
local function checkDeal(
	state: State,
	contactId: string,
	itemId: string,
	amount: number,
	seenPrice: unknown,
	isSelling: boolean
): (number?, string?)
	local contact = getConfig().Contacts[contactId] :: Contact
	local price = getPrice(contactId, itemId)
	if not price or (table.find(contact.Sells, itemId) ~= nil) ~= isSelling then
		return nil, nil
	end
	if price ~= seenPrice then
		return nil, "The price just changed. Look again first."
	end
	if amount > getLeft(state, contactId, itemId) then
		return nil, `{contact.Name} won't deal in that many right now.`
	end
	return price, nil
end

local function buy(
	player: Player,
	state: State,
	contactId: string,
	itemId: string,
	amount: number,
	seenPrice: unknown
): string?
	local price, problem = checkDeal(state, contactId, itemId, amount, seenPrice, true)
	if not price then
		return problem
	end
	local contact = getConfig().Contacts[contactId] :: Contact
	local wasBought, reason = getConfig().Purchase(
		player,
		price * amount,
		`Deal with {contact.Name}`,
		function()
			return getConfig().AddItem(player, itemId, amount)
		end
	)
	if not wasBought then
		return reason
	end
	addDeal(state, contactId, itemId, amount)
	return "It's yours. Sell it to someone else, and don't hang around."
end

local function sell(
	player: Player,
	state: State,
	contactId: string,
	itemId: string,
	amount: number,
	seenPrice: unknown
): string?
	local price, problem = checkDeal(state, contactId, itemId, amount, seenPrice, false)
	if not price then
		return problem
	end
	local contact = getConfig().Contacts[contactId] :: Contact
	local total = price * amount
	local heat = getHeat(state)
	local wasRemoved, reason = getConfig().RemoveItem(player, itemId, amount)
	if not wasRemoved then
		return reason
	end
	if getConfig().Roll() < heat / MAX_HEAT * MAX_RISK then
		addDeal(state, contactId, itemId, amount)
		-- One trap is enough. Less heat makes another one right after it unlikely.
		setHeat(state, heat / 2)
		report(player, "Trap", total)
		return "🚨 It was a trap! You got away, but the goods are gone."
	end
	if not getConfig().Grant(player, total, `Deal with {contact.Name}`) then
		getConfig().AddItem(player, itemId, amount)
		return "You can't carry that much cash. Put some in the bank first."
	end
	addDeal(state, contactId, itemId, amount)
	setHeat(state, heat + math.ceil(total / HEAT_VALUE))
	report(player, "Sale", total)
	return nil
end

-- Hands over a stash. What doesn't fit in the bag is paid for instead.
local function finishPickup(player: Player): boolean
	local settings = getConfig()
	local state = settings.GetState(player)
	if not state then
		return false
	end
	local stash = settings.Stashes[1 + math.floor(settings.Roll() * #settings.Stashes)]
	local value, spill = 0, 0
	for itemId, amount in stash do
		local worth = (settings.Goods[itemId] :: Good).Price * amount
		value += worth
		if not settings.AddItem(player, itemId, amount) then
			spill += math.round(worth * SPILL_SHARE)
		end
	end
	if spill > 0 then
		settings.Grant(player, spill, "Goods that didn't fit")
	end
	setHeat(state, getHeat(state) + PICKUP_HEAT)
	report(player, "Pickup", value)
	settings.OnChanged(player)
	settings.Notify(
		player,
		if spill > 0
			then "🌙 You found it all. Your bag was full, so you were paid for the rest."
			else "🌙 You found it all, and it's in your bag. Sell it to a contact."
	)
	return true
end

local function startPickup(player: Player, state: State, position: Vector3): string?
	local now = os.time()
	if now < state.NextPickupAt then
		return "There's nothing to pick up yet. Come back later."
	end
	local problem = getConfig().StartPickup(player, position, function()
		return finishPickup(player)
	end)
	if problem then
		return problem
	end
	-- From the start, so quitting one doesn't open the way to another.
	state.NextPickupAt = now + PICKUP_SECONDS
	return "Three stashes are hidden in the city. Search them all."
end

--[[
	Handles one request from a client. Nothing in it is trusted.
]]
function Module:HandleRequest(
	player: Player,
	action: unknown,
	itemId: unknown,
	amount: unknown,
	seenPrice: unknown
)
	local visit = visits[player]
	local state = getConfig().GetState(player)
	if not limiter:Allow(player) or not visit or not state then
		return
	end
	local message: string?
	if not Reach.isNear(player, visit.Position, CONTACT_DISTANCE) then
		message = "They won't shout across the street. Get closer."
	elseif action == "Pickup" then
		message = startPickup(player, state, visit.Position)
	elseif
		typeof(itemId) ~= "string"
		or typeof(amount) ~= "number"
		or amount % 1 ~= 0
		or amount < 1
	then
		return
	elseif action == "Buy" then
		message = buy(player, state, visit.ContactId, itemId, amount, seenPrice)
	elseif action == "Sell" then
		message = sell(player, state, visit.ContactId, itemId, amount, seenPrice)
	end
	if message then
		getConfig().Notify(player, message)
	end
	getConfig().OnChanged(player)
	MarketNetwork.Changed:FireClient(player, createView(state, visit.ContactId))
end

function Module:Start()
	MarketNetwork.Request.OnServerEvent:Connect(function(player, action, itemId, amount, seenPrice)
		Module:HandleRequest(player, action, itemId, amount, seenPrice)
	end)
	Players.PlayerRemoving:Connect(function(player)
		visits[player] = nil
	end)
end

return Module

--!strict

--[[
	What each player owns and wears, and their saved outfits. A look only ever holds things
	its player owns, whatever a client asks for.
]]

const Players = game:GetService("Players")

const CosmeticNetwork = require("./CosmeticNetwork")
const CosmeticTypes = require("./CosmeticTypes")
const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")

type Look = CosmeticTypes.Look
-- What a store sells right now, by item id. Left is missing when it never runs out.
export type Offer = { Goods: { [string]: { Price: number, Left: number? }? }, Seller: string? }
export type Config = {
	-- The player's saved record, or nil while it can't be changed.
	GetRecord: (player: Player) -> CosmeticTypes.Wardrobe?,
	-- Nil for an id that isn't an item.
	GetSlot: (id: string) -> string?,
	GetOffer: (store: string) -> Offer?,
	-- Charges the player and calls give, both or neither. Returns whether it did, and what to
	-- tell them. It must not yield.
	Sell: (player: Player, store: string, id: string, give: () -> ()) -> (boolean, string?),
	-- Why the player can't change clothes right now, or nil when they can.
	GetObstacle: (player: Player) -> string?,
	-- When what the player wears may have changed.
	OnChanged: (player: Player, look: Look) -> (),
	Notify: (player: Player, message: string) -> (),
	Save: (player: Player) -> (),
}

const STORE_DISTANCE = 16

local Module = {}

local config = nil :: Config?
local openStores = {} :: { [Player]: { Name: string, Position: Vector3 }? }
local limiter = RateLimiter.new(6)

local function getConfig(): Config
	if not config then
		error("CosmeticServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
end

-- Shows the player what they own and wear, and dresses them in it.
function Module:Refresh(player: Player)
	local record = getConfig().GetRecord(player)
	if record then
		CosmeticNetwork.Changed:FireClient(player, record)
		getConfig().OnChanged(player, record.Equipped)
	end
end

-- Lets the player buy from this store while they stay near, and opens it on their screen.
function Module:Open(player: Player, store: string, position: Vector3)
	local offer = getConfig().GetOffer(store)
	if offer then
		openStores[player] = { Name = store, Position = position }
		CosmeticNetwork.Opened:FireClient(player, store, offer, position, STORE_DISTANCE)
	end
end

-- The look a client asks for, or nil when any of it isn't theirs to wear.
local function readLook(record: CosmeticTypes.Wardrobe, value: unknown): Look?
	if typeof(value) ~= "table" then
		return nil
	end
	local look = {} :: Look
	-- At most one pass for each slot: a wrong one ends it.
	for slot, id in value :: { [unknown]: unknown } do
		if typeof(slot) ~= "string" or typeof(id) ~= "string" then
			return nil
		elseif not record.Owned[id] or getConfig().GetSlot(id) ~= slot then
			return nil
		end
		look[slot] = id
	end
	return look
end

local function getOutfitKey(index: unknown): string?
	if typeof(index) ~= "number" or index % 1 ~= 0 then
		return nil
	end
	return if index >= 1 and index <= CosmeticTypes.MaxOutfits then tostring(index) else nil
end

local function buy(
	player: Player,
	record: CosmeticTypes.Wardrobe,
	id: unknown,
	seenPrice: unknown
): string?
	local open = openStores[player]
	local offer = open and getConfig().GetOffer(open.Name)
	local goods = if offer and typeof(id) == "string" then offer.Goods[id] else nil
	if not open or not goods or typeof(id) ~= "string" then
		return nil
	elseif record.Owned[id] then
		return "You have that already."
	elseif not Reach.isNear(player, open.Position, STORE_DISTANCE) then
		return "You're too far from the store."
	elseif goods.Price ~= seenPrice then
		return "The price just changed. Look again before you buy."
	elseif goods.Left == 0 then
		return "That's sold out."
	end
	local wasSold, message = getConfig().Sell(player, open.Name, id, function()
		record.Owned[id] = true
	end)
	local slot = getConfig().GetSlot(id)
	if wasSold and slot then
		record.Equipped[slot] = id
	end
	return message
end

local function wear(record: CosmeticTypes.Wardrobe, value: unknown): string?
	local look = readLook(record, value)
	if look then
		record.Equipped = look
	end
	return nil
end

const ACTIONS = {
	Buy = function(
		player: Player,
		record: CosmeticTypes.Wardrobe,
		first: unknown,
		second: unknown
	): string?
		return buy(player, record, first, second)
	end,
	Wear = function(_: Player, record: CosmeticTypes.Wardrobe, first: unknown): string?
		return wear(record, first)
	end,
	SaveOutfit = function(
		_: Player,
		record: CosmeticTypes.Wardrobe,
		first: unknown,
		second: unknown
	): string?
		local key, look = getOutfitKey(first), readLook(record, second)
		if not key or not look then
			return nil
		end
		local outfits = record.Outfits or {}
		outfits[key] = look
		record.Outfits = outfits
		return `👕 Outfit {key} is saved.`
	end,
	WearOutfit = function(_: Player, record: CosmeticTypes.Wardrobe, first: unknown): string?
		local key = getOutfitKey(first)
		local outfit = key and record.Outfits and record.Outfits[key]
		return if outfit then wear(record, outfit) else nil
	end,
} :: {
	[string]: ((
		player: Player,
		record: CosmeticTypes.Wardrobe,
		first: unknown,
		second: unknown
	) -> string?)?,
}

-- Handles one request from a client. Nothing in it is trusted.
function Module:HandleRequest(player: Player, action: unknown, first: unknown, second: unknown)
	local run = if typeof(action) == "string" then ACTIONS[action] else nil
	local record = getConfig().GetRecord(player)
	if not limiter:Allow(player) or not run or not record then
		return
	end
	local obstacle = getConfig().GetObstacle(player)
	if obstacle then
		getConfig().Notify(player, obstacle)
		return
	end
	local message = run(player, record, first, second)
	if message then
		getConfig().Notify(player, message)
	end
	getConfig().Save(player)
	Module:Refresh(player)
	local open = openStores[player]
	if action == "Buy" and open then
		-- The stock or the prices may be different now.
		CosmeticNetwork.Opened:FireClient(player, open.Name, getConfig().GetOffer(open.Name))
	end
end

function Module:Start()
	CosmeticNetwork.Request.OnServerEvent:Connect(function(player, action, first, second)
		Module:HandleRequest(player, action, first, second)
	end)
	Players.PlayerRemoving:Connect(function(player)
		openStores[player] = nil
	end)
end

return Module

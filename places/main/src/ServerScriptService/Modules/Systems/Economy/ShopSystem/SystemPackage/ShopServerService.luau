--!strict

const Players = game:GetService("Players")

const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")
const ShopNetwork = require("./ShopNetwork")
const ShopTypes = require("./ShopTypes")

type Offer = ShopTypes.Offer
export type Config = {
	-- What the shop sells right now, or nil when it sells nothing.
	GetOffer: (shopName: string) -> Offer?,
	-- Charges the player and hands over the items, both or neither. Returns a message to
	-- show. It must not yield, or the offer could change before the money moves.
	Sell: (
		player: Player,
		shopName: string,
		offer: Offer,
		itemId: string,
		amount: number
	) -> string?,
	Notify: (player: Player, message: string) -> (),
}

const SHOP_DISTANCE = 16
const MAX_AMOUNT = ShopTypes.MaxAmount

local Module = {}

local config = nil :: Config?
local openShops = {} :: { [Player]: { Name: string, Position: Vector3 }? }
local limiter = RateLimiter.new(10)

local function getConfig(): Config
	if not config then
		error("ShopServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
end

-- Lets the player buy from this shop while they stay near, and opens it on their screen.
-- Returns false when the shop sells nothing.
function Module:Open(player: Player, shopName: string, position: Vector3): boolean
	local offer = getConfig().GetOffer(shopName)
	if not offer then
		return false
	end
	openShops[player] = { Name = shopName, Position = position }
	ShopNetwork.Opened:FireClient(player, shopName, offer, position, SHOP_DISTANCE)
	return true
end

-- The shop the player opened, while they are still at its checkout.
function Module:GetOpen(player: Player): { Name: string, Position: Vector3 }?
	local open = openShops[player]
	return if open and Reach.isNear(player, open.Position, SHOP_DISTANCE) then open else nil
end

--[[
	Handles one request from a client. The shop is the one they opened and the price is
	the server's. The price they saw only stops the sale when it has changed since.
]]
function Module:HandleBuy(player: Player, itemId: unknown, amount: unknown, seenPrice: unknown)
	local settings = getConfig()
	local open = openShops[player]
	if
		not limiter:Allow(player)
		or not open
		or typeof(itemId) ~= "string"
		or typeof(amount) ~= "number"
		or amount % 1 ~= 0
		or amount < 1
		or amount > MAX_AMOUNT
	then
		return
	end
	local offer = settings.GetOffer(open.Name)
	local goods = offer and offer.Goods[itemId]
	if not offer or not goods then
		return
	end
	local message: string?
	if not Reach.isNear(player, open.Position, SHOP_DISTANCE) then
		message = "You're too far from the checkout."
	elseif goods.Price ~= seenPrice then
		message = "The price just changed. Look again before you buy."
	elseif goods.Left and goods.Left < amount then
		message = if goods.Left > 0 then `There are only {goods.Left} left.` else "That's sold out."
	else
		message = settings.Sell(player, open.Name, offer, itemId, amount)
	end
	if message then
		settings.Notify(player, message)
	end
	ShopNetwork.Changed:FireClient(player, settings.GetOffer(open.Name))
end

function Module:Start()
	ShopNetwork.Buy.OnServerEvent:Connect(function(player, itemId, amount, seenPrice)
		Module:HandleBuy(player, itemId, amount, seenPrice)
	end)
	Players.PlayerRemoving:Connect(function(player)
		openShops[player] = nil
	end)
end

return Module

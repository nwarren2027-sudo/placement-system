--!strict

const Players = game:GetService("Players")

const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")
const ShopNetwork = require("./ShopNetwork")

export type Shop = { Name: string, Prices: { [string]: number? } }
export type Config = {
	-- Charges the player and hands over the item, both or neither. Returns a message to show.
	Sell: (player: Player, itemId: string, price: number, shopName: string) -> string?,
	Notify: (player: Player, message: string) -> (),
}

const SHOP_DISTANCE = 16

local Module = {}

local config = nil :: Config?
local openShops = {} :: { [Player]: { Shop: Shop, Position: Vector3 }? }
local limiter = RateLimiter.new(10)

function Module:Configure(newConfig: Config)
	config = newConfig
end

-- Lets the player buy from this shop while they stay near, and opens it on their screen.
function Module:Open(player: Player, shop: Shop, position: Vector3)
	openShops[player] = { Shop = shop, Position = position }
	ShopNetwork.Opened:FireClient(player, shop.Name, shop.Prices, position, SHOP_DISTANCE)
end

--[[
	Handles one request from a client. Only the item comes from them: the shop is the
	one they opened, and the price is the server's.
]]
function Module:HandleBuy(player: Player, itemId: unknown)
	if not config then
		error("ShopServerService:Configure must be called first")
	end
	local open = openShops[player]
	if not limiter:Allow(player) or not open or typeof(itemId) ~= "string" then
		return
	end
	local price = open.Shop.Prices[itemId]
	if not price then
		return
	end
	local message = if Reach.isNear(player, open.Position, SHOP_DISTANCE)
		then config.Sell(player, itemId, price, open.Shop.Name)
		else "You're too far from the checkout."
	if message then
		config.Notify(player, message)
	end
end

function Module:Start()
	ShopNetwork.Buy.OnServerEvent:Connect(function(player, itemId)
		Module:HandleBuy(player, itemId)
	end)
	Players.PlayerRemoving:Connect(function(player)
		openShops[player] = nil
	end)
end

return Module

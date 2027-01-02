--!strict

--[[
	How a store's prices and stock come about, and how a sale is paid for. A player's
	business sells its own stock. When none can, the city keeps the store going.
]]

const Players = game:GetService("Players")

const BusinessCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Economy/BusinessSystem/Implementation/BusinessCatalog"
)
const BusinessRules = require(
	"@game/ServerScriptService/Modules/Systems/Economy/BusinessSystem/SystemPackage/BusinessRules"
)
const BusinessServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/BusinessSystem/SystemPackage/BusinessServerService"
)
const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const ShopTypes = require("../SystemPackage/ShopTypes")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

export type Sale = {
	Name: string,
	-- Of one, without an owner's own price level.
	UsualPrice: number,
	Price: number,
	Amount: number,
	SellerId: number?,
	-- Hands the goods over, or returns false and why not.
	Give: () -> (boolean, string?),
	TakeBack: () -> (),
}

local Module = {}

-- Dear items use up more of a business's stock than snacks do.
local function getUnits(usualPrice: number, business: BusinessRules.Business): number
	return math.max(1, math.ceil(usualPrice / business.UnitPrice))
end

-- What a store offers right now, from its usual prices by id.
function Module.getOffer(shopName: string, prices: { [string]: number }): ShopTypes.Offer
	local businessId = BusinessCatalog.findByName(shopName)
	local business = businessId and BusinessCatalog.Businesses[businessId]
	local owned = businessId and BusinessServerService:GetOffer(businessId)
	local goods = {} :: { [string]: ShopTypes.Goods? }
	for id, usualPrice in prices do
		goods[id] = if owned and business
			then {
				Price = BusinessRules.getPrice(owned.Company, usualPrice),
				Left = owned.Company.Stock // getUnits(usualPrice, business),
			}
			else { Price = usualPrice }
	end
	return {
		Goods = goods,
		Seller = owned and owned.OwnerName,
		SellerId = owned and owned.OwnerId,
	}
end

-- Takes the money and hands over the goods, both or neither. Returns whether it did, and
-- why not.
function Module.sell(player: Player, shopName: string, sale: Sale): (boolean, string?)
	local price, sellerId = sale.Price * sale.Amount, sale.SellerId
	local businessId = BusinessCatalog.findByName(shopName)
	local business = businessId and BusinessCatalog.Businesses[businessId]
	local name = if sale.Amount > 1 then `{sale.Amount} x {sale.Name}` else sale.Name
	local wasBought, problem = CurrencyServerService:Purchase(
		player,
		price,
		`{name}, {shopName}`,
		function()
			local wasGiven, giveProblem = sale.Give()
			if not wasGiven or not sellerId or not businessId or not business then
				return wasGiven, giveProblem
			end
			local units = getUnits(sale.UsualPrice, business) * sale.Amount
			if BusinessServerService:SellGoods(businessId, sellerId, units, price) then
				return true, nil
			end
			sale.TakeBack()
			return false, "That's sold out."
		end
	)
	if not wasBought then
		return false, problem
	end
	DataServerService:SaveSoon(player)
	local seller = sellerId and Players:GetPlayerByUserId(sellerId)
	if seller and seller ~= player then
		InteractionServerService:Notify(
			seller,
			`🛒 {player.DisplayName} bought {name} at {shopName} for {formatMoney(price)}.`
		)
	end
	return true, `Bought {name}.`
end

return Module

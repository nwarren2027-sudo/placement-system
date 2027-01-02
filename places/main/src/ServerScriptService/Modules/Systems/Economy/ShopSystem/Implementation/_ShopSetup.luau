--!strict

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
const InventoryServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/SystemPackage/InventoryServerService"
)
const ItemCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemCatalog"
)
const ShopCatalog = require("./ShopCatalog")
const ShopServerService = require("../SystemPackage/ShopServerService")
const ShopTypes = require("../SystemPackage/ShopTypes")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

local Module = {}

-- The checkout's building is the closest thing above it with a name in the catalog.
local function findShop(target: Instance): string?
	local building = target.Parent
	while building do
		if ShopCatalog.Shops[building.Name] then
			return building.Name
		end
		building = building.Parent
	end
	return nil
end

-- Dear items use up more of a business's stock than snacks do.
local function getUnits(usualPrice: number, business: BusinessRules.Business): number
	return math.max(1, math.ceil(usualPrice / business.UnitPrice))
end

-- A player's business sells its own stock. When none can, the city keeps the shop going.
local function getOffer(shopName: string): ShopTypes.Offer?
	local prices = ShopCatalog.Shops[shopName]
	if not prices then
		return nil
	end
	local businessId = BusinessCatalog.findByName(shopName)
	local business = businessId and BusinessCatalog.Businesses[businessId]
	local owned = businessId and BusinessServerService:GetOffer(businessId)
	local goods = {} :: { [string]: ShopTypes.Goods? }
	for itemId, usualPrice in prices :: { [string]: number } do
		goods[itemId] = if owned and business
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

local function sell(
	player: Player,
	shopName: string,
	offer: ShopTypes.Offer,
	itemId: string,
	amount: number
): string?
	local item, goods = ItemCatalog.Items[itemId], offer.Goods[itemId]
	local prices = ShopCatalog.Shops[shopName]
	local usualPrice = prices and prices[itemId]
	if not item or not goods or not usualPrice then
		return nil
	end
	local price = goods.Price * amount
	local businessId = BusinessCatalog.findByName(shopName)
	local business = businessId and BusinessCatalog.Businesses[businessId]
	local sellerId = offer.SellerId
	local name = if amount > 1 then `{amount} x {item.Name}` else item.Name
	local wasBought, problem = CurrencyServerService:Purchase(
		player,
		price,
		`{name}, {shopName}`,
		function()
			local wasAdded, bagProblem = InventoryServerService:Add(player, itemId, amount)
			if not wasAdded or not sellerId or not businessId or not business then
				return wasAdded, bagProblem
			end
			local units = getUnits(usualPrice, business) * amount
			if BusinessServerService:SellGoods(businessId, sellerId, units, price) then
				return true, nil
			end
			InventoryServerService:Remove(player, itemId, amount)
			return false, "That's sold out."
		end
	)
	if not wasBought then
		return problem
	end
	DataServerService:SaveSoon(player)
	local seller = sellerId and Players:GetPlayerByUserId(sellerId)
	if seller and seller ~= player then
		InteractionServerService:Notify(
			seller,
			`🛒 {player.DisplayName} bought {name} at {shopName} for {formatMoney(price)}.`
		)
	end
	return `Bought {name}.`
end

function Module:Init()
	ShopServerService:Configure({
		GetOffer = getOffer,
		Sell = sell,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
	})
	InteractionServerService:Register("Register", {
		ActionText = "Shop",
		ObjectText = "Checkout",
		MaxDistance = 9,
		Use = function(player, target)
			local shop = findShop(target)
			if shop and ShopServerService:Open(player, shop, target:GetPivot().Position) then
				return nil
			end
			return "This shop isn't open yet."
		end,
	})
end

return Module

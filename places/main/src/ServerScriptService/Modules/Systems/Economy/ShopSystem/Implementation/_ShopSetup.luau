--!strict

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
const ShopSale = require("./ShopSale")
const ShopServerService = require("../SystemPackage/ShopServerService")
const ShopTypes = require("../SystemPackage/ShopTypes")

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

local function getOffer(shopName: string): ShopTypes.Offer?
	local prices = ShopCatalog.Shops[shopName]
	return prices and ShopSale.getOffer(shopName, prices :: { [string]: number })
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
	local _, message = ShopSale.sell(player, shopName, {
		Name = item.Name,
		UsualPrice = usualPrice,
		Price = goods.Price,
		Amount = amount,
		SellerId = offer.SellerId,
		Give = function()
			return InventoryServerService:Add(player, itemId, amount)
		end,
		TakeBack = function()
			InventoryServerService:Remove(player, itemId, amount)
		end,
	})
	return message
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

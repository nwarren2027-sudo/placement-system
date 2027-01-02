--!strict

const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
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

local Module = {}

-- The checkout's building is the closest thing above it with a name in the catalog.
local function findShop(target: Instance): ShopServerService.Shop?
	local building = target.Parent
	while building do
		local prices = ShopCatalog.Shops[building.Name]
		if prices then
			return { Name = building.Name, Prices = prices }
		end
		building = building.Parent
	end
	return nil
end

function Module:Init()
	ShopServerService:Configure({
		Sell = function(player, itemId, price, shopName)
			local item = ItemCatalog.Items[itemId]
			if not item then
				return nil
			end
			local wasBought, problem = CurrencyServerService:Purchase(
				player,
				price,
				`{item.Name}, {shopName}`,
				function()
					return InventoryServerService:Add(player, itemId, 1)
				end
			)
			return if wasBought then `Bought {item.Name}.` else problem
		end,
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
			if not shop then
				return "This shop isn't open yet."
			end
			ShopServerService:Open(player, shop, target:GetPivot().Position)
			return nil
		end,
	})
end

return Module

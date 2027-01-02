--!strict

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
const TradeServerService = require("../SystemPackage/TradeServerService")

local Module = {}

function Module:Init()
	TradeServerService:Configure({
		GetCash = function(player)
			local data = DataServerService:GetData(player)
			return if data then data.Currency.Cash else 0
		end,
		GetCount = function(player, itemId)
			return InventoryServerService:GetCount(player, itemId)
		end,
		Exchange = function(first, firstOffer, second, secondOffer)
			return CurrencyServerService:Exchange(
				first,
				firstOffer.Cash,
				second,
				secondOffer.Cash,
				function()
					return InventoryServerService:Exchange(
						first,
						firstOffer.Items,
						second,
						secondOffer.Items
					)
				end
			)
		end,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
	})
end

return Module

--!strict

const BusinessCatalog = require("./BusinessCatalog")
const BusinessServerService = require("../SystemPackage/BusinessServerService")
const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)

local Module = {}

function Module:Init()
	BusinessServerService:Configure({
		Businesses = BusinessCatalog.Businesses,
		MaxOwned = BusinessCatalog.MaxOwned,
		SaleShare = BusinessCatalog.SaleShare,
		GetOwned = function(player)
			local data = DataServerService:GetData(player)
			return data and data.Businesses.Owned
		end,
		Purchase = function(player, price, text, deliver)
			return CurrencyServerService:Purchase(player, price, text, deliver)
		end,
		Grant = function(player, amount, text)
			return CurrencyServerService:Grant(player, amount, text)
		end,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		OnChanged = function(player)
			DataServerService:SaveSoon(player)
		end,
	})
	DataServerService:ObserveLoaded(function(player)
		BusinessServerService:Refresh(player)
		-- Workers who were here first find out that the owner's business is open again.
		BusinessServerService:RefreshStaff(player)
	end)
	InteractionServerService:Register("Business", {
		ActionText = "See this business",
		ObjectText = "Business",
		MaxDistance = 9,
		Use = function(player, target)
			local businessId = target:GetAttribute("Business")
			if typeof(businessId) == "string" then
				BusinessServerService:OpenOffice(player, businessId, target:GetPivot().Position)
			end
			return nil
		end,
	})
end

return Module

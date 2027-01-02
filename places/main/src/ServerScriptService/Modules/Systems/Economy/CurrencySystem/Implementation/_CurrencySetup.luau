--!strict

const CurrencyServerService = require("../SystemPackage/CurrencyServerService")
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)

local Module = {}

function Module:Init()
	CurrencyServerService:Configure({
		GetAccount = function(player)
			local data = DataServerService:GetData(player)
			return data and data.Currency
		end,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		OnTransferred = function(player)
			DataServerService:SaveSoon(player)
		end,
	})
	DataServerService:ObserveLoaded(function(player)
		CurrencyServerService:Refresh(player)
	end)
	InteractionServerService:Register("ATM", {
		ActionText = "Use",
		ObjectText = "ATM",
		MaxDistance = 8,
		Use = function(player, target)
			CurrencyServerService:OpenAtm(player, target:GetPivot().Position)
			return nil
		end,
	})
end

return Module

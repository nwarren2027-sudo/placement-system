--!strict

const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const GarageServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/GarageSystem/SystemPackage/GarageServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const TuningCatalog = require("./TuningCatalog")
const TuningServerService = require("../SystemPackage/TuningServerService")

local Module = {}

function Module:Init()
	TuningServerService:Configure({
		GetCarOut = function(player)
			return GarageServerService:GetCarOut(player)
		end,
		GetPlayersWithCarOut = function()
			return GarageServerService:GetPlayersWithCarOut()
		end,
		GetOffer = TuningCatalog.getOffer,
		Purchase = function(player, price, text, deliver)
			local wasBought, problem = CurrencyServerService:Purchase(player, price, text, deliver)
			if wasBought then
				DataServerService:SaveSoon(player)
			end
			return wasBought, problem
		end,
		Rebuild = function(player)
			GarageServerService:Rebuild(player)
		end,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
	})
	InteractionServerService:Register("Service", {
		ActionText = "Repair and upgrade",
		ObjectText = "Car service",
		MaxDistance = 9,
		Use = function(player, target)
			-- The car's condition changes all the time, and the screen shows the latest.
			GarageServerService:Refresh(player)
			return TuningServerService:Open(player, target:GetPivot().Position)
		end,
	})
end

return Module

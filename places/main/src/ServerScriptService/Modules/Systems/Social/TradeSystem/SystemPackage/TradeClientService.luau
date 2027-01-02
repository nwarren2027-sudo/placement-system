--!strict

const TradeNetwork = require("./TradeNetwork")
const TradeTypes = require("./TradeTypes")

local Module = {}

-- Asks the player to trade, or says yes to one who asked.
function Module:Ask(player: Player)
	TradeNetwork.Request:FireServer("Ask", player)
end

function Module:Offer(offer: TradeTypes.Offer)
	TradeNetwork.Request:FireServer("Offer", offer.Cash, offer.Items)
end

-- Answers only count for the version of the trade that was on the screen.
function Module:Answer(action: "Ready" | "Unready" | "Confirm", version: number)
	TradeNetwork.Request:FireServer(action, version)
end

function Module:Cancel()
	TradeNetwork.Request:FireServer("Cancel")
end

function Module:ObserveAsked(listener: (from: Player) -> ())
	TradeNetwork.Asked.OnClientEvent:Connect(listener)
end

function Module:ObserveChanged(listener: (view: TradeTypes.View?) -> ())
	TradeNetwork.Changed.OnClientEvent:Connect(listener)
end

return Module

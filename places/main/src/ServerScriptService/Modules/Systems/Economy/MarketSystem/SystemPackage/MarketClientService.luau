--!strict

const MarketNetwork = require("./MarketNetwork")
const MarketTypes = require("./MarketTypes")

local Module = {}

-- Asks the server for a deal at the price shown.
function Module:Deal(action: "Buy" | "Sell", itemId: string, amount: number, price: number)
	MarketNetwork.Request:FireServer(action, itemId, amount, price)
end

function Module:StartPickup()
	MarketNetwork.Request:FireServer("Pickup")
end

function Module:ObserveOpened(listener: (
	view: MarketTypes.View,
	position: Vector3,
	distance: number
) -> ())
	MarketNetwork.Opened.OnClientEvent:Connect(listener)
end

function Module:ObserveChanged(listener: (view: MarketTypes.View) -> ())
	MarketNetwork.Changed.OnClientEvent:Connect(listener)
end

return Module

--!strict

const ShopNetwork = require("./ShopNetwork")
const ShopTypes = require("./ShopTypes")

type OpenedListener = (
	name: string,
	offer: ShopTypes.Offer,
	position: Vector3,
	distance: number
) -> ()

local Module = {}

-- Asks the server to sell this many from the shop that is open, at the price shown.
function Module:Buy(itemId: string, amount: number, price: number)
	ShopNetwork.Buy:FireServer(itemId, amount, price)
end

function Module:ObserveOpened(listener: OpenedListener)
	ShopNetwork.Opened.OnClientEvent:Connect(listener)
end

-- Runs the listener with the open shop's stock and prices after each try to buy.
function Module:ObserveChanged(listener: (offer: ShopTypes.Offer?) -> ())
	ShopNetwork.Changed.OnClientEvent:Connect(listener)
end

return Module

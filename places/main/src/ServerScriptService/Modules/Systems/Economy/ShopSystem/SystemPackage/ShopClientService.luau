--!strict

const ShopNetwork = require("./ShopNetwork")

type OpenedListener = (
	name: string,
	prices: { [string]: number },
	position: Vector3,
	distance: number
) -> ()

local Module = {}

-- Asks the server to sell one of this item from the shop that is open.
function Module:Buy(itemId: string)
	ShopNetwork.Buy:FireServer(itemId)
end

function Module:ObserveOpened(listener: OpenedListener)
	ShopNetwork.Opened.OnClientEvent:Connect(listener)
end

return Module

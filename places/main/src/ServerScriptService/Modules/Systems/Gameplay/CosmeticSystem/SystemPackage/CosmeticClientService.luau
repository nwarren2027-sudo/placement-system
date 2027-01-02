--!strict

const CosmeticNetwork = require("./CosmeticNetwork")
const CosmeticTypes = require("./CosmeticTypes")

export type Goods = { [string]: { Price: number, Left: number? }? }
export type Offer = { Goods: Goods, Seller: string? }
type Opened = (store: string, offer: Offer, position: Vector3?, distance: number?) -> ()

local Module = {}

local wardrobe: CosmeticTypes.Wardrobe = { Owned = {}, Equipped = {} }
local listeners = {} :: { () -> () }
local openedListeners = {} :: { Opened }

function Module:GetWardrobe(): CosmeticTypes.Wardrobe
	return wardrobe
end

function Module:ObserveChanged(listener: () -> ())
	table.insert(listeners, listener)
	listener()
end

-- Runs when a store opens, and without a position for its new offer after a try to buy.
function Module:ObserveOpened(listener: Opened)
	table.insert(openedListeners, listener)
end

-- Asks the server, which answers with a message and the new wardrobe.
function Module:Request(action: string, ...: unknown)
	CosmeticNetwork.Request:FireServer(action, ...)
end

function Module:Init()
	CosmeticNetwork.Changed.OnClientEvent:Connect(function(newWardrobe)
		wardrobe = newWardrobe
		for _, listener in listeners do
			listener()
		end
	end)
	CosmeticNetwork.Opened.OnClientEvent:Connect(function(store, offer, position, distance)
		for _, listener in openedListeners do
			listener(store, offer, position, distance)
		end
	end)
end

return Module

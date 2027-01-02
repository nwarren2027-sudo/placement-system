--!strict

const InventoryNetwork = require("./InventoryNetwork")
const InventoryRules = require("./InventoryRules")

type Action = "Equip" | "Unequip" | "Store" | "Take" | "Drop" | "Give"

local Module = {}

local inventory = { Items = {}, Equipped = {}, Storage = {} } :: InventoryRules.Inventory
local changedListeners = {} :: { () -> () }
local storageListeners = {} :: { (position: Vector3, distance: number) -> () }

-- The latest copy the server sent. Changing it does nothing.
function Module:GetInventory(): InventoryRules.Inventory
	return inventory
end

function Module:ObserveChanged(listener: () -> ())
	table.insert(changedListeners, listener)
	listener()
end

--[[
	Runs the listener when the player opens their storage, with where it is and how
	far from it they can go before it closes.
]]
function Module:ObserveStorageOpened(listener: (position: Vector3, distance: number) -> ())
	table.insert(storageListeners, listener)
end

-- Asks the server. The inventory changes only if it agrees.
function Module:Request(action: Action, id: string, amount: number, target: Player?)
	InventoryNetwork.Request:FireServer(action, id, amount, target)
end

function Module:Init()
	InventoryNetwork.Changed.OnClientEvent:Connect(function(newInventory)
		inventory = newInventory
		for _, listener in changedListeners do
			listener()
		end
	end)
	InventoryNetwork.StorageOpened.OnClientEvent:Connect(function(position, distance)
		for _, listener in storageListeners do
			listener(position, distance)
		end
	end)
end

return Module

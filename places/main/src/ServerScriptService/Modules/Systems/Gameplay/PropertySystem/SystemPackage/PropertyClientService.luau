--!strict

const PropertyNetwork = require("./PropertyNetwork")

export type Deed = { AcquiredAt: number, IsOpen: boolean?, Keys: { [string]: string }? }
export type Host = { UserId: number, Name: string, CanEnter: boolean }
export type Visit = { Id: string, Position: Vector3, Distance: number, Hosts: { Host } }
type Action = "Buy" | "Sell" | "Lock" | "Unlock" | "Enter" | "GiveKey" | "TakeKey"

local Module = {}

local owned = {} :: { [string]: Deed? }
local changedListeners = {} :: { () -> () }

-- The latest copy the server sent. Changing it does nothing.
function Module:GetOwned(): { [string]: Deed? }
	return owned
end

-- Asks the server. Nothing changes unless it agrees.
function Module:Request(action: Action, propertyId: string, userId: number?)
	PropertyNetwork.Request:FireServer(action, propertyId, userId)
end

function Module:ObserveChanged(listener: () -> ())
	table.insert(changedListeners, listener)
	listener()
end

-- Runs the listener when the player uses a property's door.
function Module:ObserveOpened(listener: (visit: Visit) -> ())
	PropertyNetwork.Opened.OnClientEvent:Connect(function(propertyId, position, distance, hosts)
		listener({ Id = propertyId, Position = position, Distance = distance, Hosts = hosts })
	end)
end

function Module:Init()
	PropertyNetwork.Changed.OnClientEvent:Connect(function(newOwned)
		owned = newOwned
		for _, listener in changedListeners do
			listener()
		end
	end)
end

return Module

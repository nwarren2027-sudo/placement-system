--!strict

const GarageNetwork = require("./GarageNetwork")

export type State = {
	Owned: { [string]: { Model: string, [string]: any } },
	OutId: string?,
	IsLocked: boolean,
}
export type Visit = {
	Name: string,
	Position: Vector3,
	Distance: number,
	-- A dealer's prices by model. Empty at a garage or dock.
	Prices: { [string]: number },
}
type Action = "Buy" | "Retrieve" | "Store" | "ToggleLock" | "Locate"

local Module = {}

local state = { Owned = {}, IsLocked = false } :: State
local changedListeners = {} :: { () -> () }
local openedListeners = {} :: { [string]: (visit: Visit) -> () }

-- The latest copy the server sent. Changing it does nothing.
function Module:GetState(): State
	return state
end

-- Asks the server. Nothing changes unless it agrees.
function Module:Request(action: Action, target: string?)
	GarageNetwork.Request:FireServer(action, target)
end

function Module:ObserveChanged(listener: () -> ())
	table.insert(changedListeners, listener)
	listener()
end

-- Runs the listener when the server answers a Locate request.
function Module:ObserveLocated(listener: (position: Vector3) -> ())
	GarageNetwork.Located.OnClientEvent:Connect(listener)
end

-- Sets what opens when the player uses a dealer's desk, a garage, or a dock.
function Module:SetOpener(kind: "Dealer" | "Garage" | "Dock", listener: (visit: Visit) -> ())
	openedListeners[kind] = listener
end

function Module:Init()
	GarageNetwork.Changed.OnClientEvent:Connect(function(owned, outId, isLocked)
		state = { Owned = owned, OutId = outId, IsLocked = isLocked }
		for _, listener in changedListeners do
			listener()
		end
	end)
	GarageNetwork.Opened.OnClientEvent:Connect(function(kind, name, position, distance, prices)
		local listener = openedListeners[kind]
		if listener then
			listener({
				Name = name,
				Position = position,
				Distance = distance,
				Prices = prices or {},
			})
		end
	end)
end

return Module

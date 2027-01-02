--!strict

const BusinessNetwork = require("./BusinessNetwork")
const BusinessRules = require("./BusinessRules")

-- A business someone hired the player at.
export type Job = {
	Id: string,
	OwnerId: number,
	OwnerName: string,
	Role: BusinessRules.Role,
	Company: BusinessRules.Company,
}
export type Visit = { Id: string, Position: Vector3, Distance: number }
type Owned = { [string]: BusinessRules.Company? }
type Action =
	"Buy"
	| "Sell"
	| "Collect"
	| "Open"
	| "Close"
	| "Upgrade"
	| "Order"
	| "Haul"
	| "Price"
	| "Hire"
	| "Promote"
	| "Demote"
	| "Fire"

local Module = {}

local owned = {} :: Owned
local jobs = {} :: { Job }
local changedListeners = {} :: { () -> () }

-- The latest copies the server sent. Changing them does nothing.
function Module:GetOwned(): Owned
	return owned
end

function Module:GetJobs(): { Job }
	return jobs
end

-- Asks the server. Nothing changes unless it agrees.
function Module:Request(
	action: Action,
	businessId: string,
	ownerId: number,
	value: (number | string)?
)
	BusinessNetwork.Request:FireServer(action, businessId, ownerId, value)
end

function Module:ObserveChanged(listener: () -> ())
	table.insert(changedListeners, listener)
	listener()
end

-- Runs the listener when the player uses a business's stand.
function Module:ObserveOpened(listener: (visit: Visit) -> ())
	BusinessNetwork.Opened.OnClientEvent:Connect(function(businessId, position, distance)
		listener({ Id = businessId, Position = position, Distance = distance })
	end)
end

function Module:Init()
	BusinessNetwork.Changed.OnClientEvent:Connect(function(newOwned, newJobs)
		owned, jobs = newOwned, newJobs
		for _, listener in changedListeners do
			listener()
		end
	end)
end

return Module

--!strict

export type Waypoint = {
	Name: string,
	Position: Vector2,
	-- Goes away without a message once the player is there.
	IsQuiet: boolean?,
}

local Module = {}

local waypoint = nil :: Waypoint?
local listeners = {} :: { () -> () }

-- Where the player is headed. Position holds world X and Z.
function Module:GetWaypoint(): Waypoint?
	return waypoint
end

-- Replaces the waypoint. Nil clears it.
function Module:SetWaypoint(newWaypoint: Waypoint?)
	waypoint = newWaypoint
	for _, listener in listeners do
		listener()
	end
end

function Module:ObserveChanged(listener: () -> ())
	table.insert(listeners, listener)
	listener()
end

return Module

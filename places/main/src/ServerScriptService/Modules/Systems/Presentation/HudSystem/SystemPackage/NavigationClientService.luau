--!strict

export type Waypoint = {
	Name: string,
	Position: Vector2,
	-- Goes away without a message once the player is there.
	IsQuiet: boolean?,
}

-- A part of a district, drawn on the map in a color of its own.
export type Area = {
	Id: string,
	-- Each place in the district belongs to the area whose center is nearest.
	Center: Vector2,
	Position: Vector2,
	Color: Color3,
	Icon: string,
}

local Module = {}

local waypoint = nil :: Waypoint?
local listeners = {} :: { () -> () }
local areas = {} :: { Area }
local areaDistrict = ""
local areaListeners = {} :: { () -> () }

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

-- The areas and the district they are in. The same centers have to come back each time.
function Module:GetAreas(): (string, { Area })
	return areaDistrict, areas
end

function Module:SetAreas(district: string, newAreas: { Area })
	areaDistrict, areas = district, newAreas
	for _, listener in areaListeners do
		listener()
	end
end

function Module:ObserveAreas(listener: () -> ())
	table.insert(areaListeners, listener)
	listener()
end

return Module

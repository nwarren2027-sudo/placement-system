--!strict

-- What is around the player right now, for the crowd and the traffic.

const CityLifeCatalog = require("./CityLifeCatalog")

export type Mover = { Position: Vector3, Speed: number }
export type Scene = {
	Eye: Vector3,
	Area: CityLifeCatalog.Area,
	IsNight: boolean,
	-- The share of the catalog's counts that this device shows.
	Share: number,
	-- Where the players are, where the city's people are, and everything that drives.
	Players: { Vector3 },
	Citizens: { Vector3 },
	Vehicles: { Mover },
	Traffic: { Mover },
}

local Module = {}

local params: RaycastParams?

local function getParams(): RaycastParams
	if not params then
		local new = RaycastParams.new()
		new.FilterType = Enum.RaycastFilterType.Include
		new.FilterDescendantsInstances =
			{ workspace:WaitForChild("SolmareBay"), workspace.Terrain :: Instance }
		new.IgnoreWater = true
		new.RespectCanCollide = true
		params = new
		return new
	end
	return params
end

-- The ground between two heights at a place, or nil where there is none.
function Module.findGround(place: Vector3, high: number, low: number): RaycastResult?
	local from = Vector3.new(place.X, high, place.Z)
	return workspace:Raycast(from, Vector3.new(0, low - high, 0), getParams())
end

function Module.isOnScreen(place: Vector3): boolean
	local _, isVisible = workspace.CurrentCamera:WorldToViewportPoint(place)
	return isVisible
end

return Module

--!strict

type Prices = { [string]: number? }

const BAYLINE: Prices = {
	Compact = 6500,
	Sedan = 12000,
	Van = 16000,
	Suv = 24000,
	Pickup = 32000,
	OffRoad = 45000,
	Muscle = 60000,
	Coupe = 110000,
	Sports = 220000,
}

local Module = {}

-- Prices by model, for each dealership on the map.
Module.Dealers = {
	["Bayline Motors"] = BAYLINE,
} :: { [string]: Prices? }

-- The dealership something is in, by the closest thing above it with a name in the list.
function Module.getDealer(item: Instance): Instance?
	local building = item.Parent
	while building and not Module.Dealers[building.Name] do
		building = building.Parent
	end
	return building
end

return Module

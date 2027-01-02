--!strict

export type Kind = "Apartment" | "House" | "Penthouse" | "Mansion"
export type Feature = { Icon: string, Text: string }
export type Property = {
	Name: string,
	Area: string,
	Kind: Kind,
	Price: number,
	-- The building on the map it is in.
	BuildingId: string,
	Features: { Feature },
}

local Module = {}

Module.SaleShare = 0.7
-- Storage slots gained with each kind of home, on top of everyone's.
Module.Storage = { Apartment = 20, House = 40, Penthouse = 60, Mansion = 100 } :: { [Kind]: number }

const ROOMS = {
	Apartment = { Icon = "🛏", Text = "1 bedroom" },
	House = { Icon = "🛏", Text = "2 bedrooms" },
	Penthouse = { Icon = "🛏", Text = "1 bedroom, study" },
	Mansion = { Icon = "🛏", Text = "3 bedrooms, gym" },
} :: { [Kind]: Feature }
const POOL = { Icon = "🏊", Text = "Pool" }
const SEA = { Icon = "🌴", Text = "By the water" }
const VIEW = { Icon = "🌇", Text = "Top floor view" }
const YARD = { Icon = "🌳", Text = "Yard" }
const GARAGE = { Icon = "🚗", Text = "Garage" }

local function define(
	name: string,
	area: string,
	kind: Kind,
	price: number,
	buildingId: string,
	extras: { Feature }
): Property
	local features = { ROOMS[kind] }
	table.move(extras, 1, #extras, 2, features)
	table.insert(features, { Icon = "📦", Text = `+{Module.Storage[kind]} storage` })
	return {
		Name = name,
		Area = area,
		Kind = kind,
		Price = price,
		BuildingId = buildingId,
		Features = features,
	}
end

-- The keys are saved with players. Never rename or reuse one.
Module.Properties = {
	PelicanHouse = define("Pelican House", "Southside", "Apartment", 32000, "SOU-027", {}),
	Marlow = define("The Marlow", "Southside", "Apartment", 38000, "SOU-099", {}),
	CoralCourt = define("Coral Court", "Solmare Beach", "Apartment", 56000, "BCH-042", {}),
	Beachwood101 = define("101 Beachwood", "Beachwood", "House", 88000, "RES-001", { YARD }),
	Beachwood103 = define("103 Beachwood", "Beachwood", "House", 96000, "RES-003", { YARD }),
	SunsetShores283 = define(
		"283 Sunset Shores",
		"Sunset Shores",
		"House",
		165000,
		"RES-183",
		{ YARD, GARAGE, SEA }
	),
	SunsetShores285 = define(
		"285 Sunset Shores",
		"Sunset Shores",
		"House",
		185000,
		"RES-185",
		{ YARD, GARAGE, SEA }
	),
	OpalBay = define("Opal Bay", "Marina District", "Penthouse", 420000, "MAR-020", { VIEW }),
	OceanaTower = define(
		"Oceana Tower",
		"Solmare Beach",
		"Penthouse",
		560000,
		"BCH-005",
		{ VIEW, POOL, SEA }
	),
	Solana = define("The Solana", "Financial District", "Penthouse", 680000, "FIN-10", { VIEW }),
	VillaMarisol = define(
		"Villa Marisol",
		"Marina District",
		"Mansion",
		1250000,
		"MAR-006",
		{ POOL, GARAGE, SEA }
	),
	CasaBrisa = define(
		"Casa Brisa",
		"Marina District",
		"Mansion",
		1450000,
		"MAR-007",
		{ POOL, GARAGE, SEA }
	),
	Glasshouse = define(
		"The Glasshouse",
		"Marina District",
		"Mansion",
		1750000,
		"MAR-008",
		{ POOL, GARAGE, SEA }
	),
} :: { [string]: Property? }

return Module

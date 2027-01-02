--!strict

const BusinessRules = require("../SystemPackage/BusinessRules")

type Kind = {
	Name: string,
	Icon: string,
	-- What it sells, as in "120 meals".
	Units: string,
	Price: number,
	UnitCost: number,
	UnitPrice: number,
	Sales: number,
	Upkeep: number,
}

-- With full stock, each kind earns its price back in about nine hours of play.
const KINDS = {
	Barber = {
		Name = "Barber shop",
		Icon = "💈",
		Units = "haircuts",
		Price = 55000,
		UnitCost = 8,
		UnitPrice = 38,
		Sales = 4,
		Upkeep = 18,
	},
	Convenience = {
		Name = "Convenience store",
		Icon = "🏪",
		Units = "snacks",
		Price = 60000,
		UnitCost = 5,
		UnitPrice = 16,
		Sales = 12,
		Upkeep = 21,
	},
	Cafe = {
		Name = "Cafe",
		Icon = "☕",
		Units = "coffees",
		Price = 80000,
		UnitCost = 4,
		UnitPrice = 22,
		Sales = 10,
		Upkeep = 32,
	},
	Market = {
		Name = "Grocery store",
		Icon = "🛒",
		Units = "groceries",
		Price = 100000,
		UnitCost = 9,
		UnitPrice = 25,
		Sales = 14,
		Upkeep = 39,
	},
	Restaurant = {
		Name = "Restaurant",
		Icon = "🍽",
		Units = "meals",
		Price = 120000,
		UnitCost = 12,
		UnitPrice = 42,
		Sales = 9,
		Upkeep = 48,
	},
	Clothing = {
		Name = "Clothing store",
		Icon = "👕",
		Units = "outfits",
		Price = 140000,
		UnitCost = 30,
		UnitPrice = 82,
		Sales = 6,
		Upkeep = 53,
	},
	Gym = {
		Name = "Gym",
		Icon = "🏋",
		Units = "day passes",
		Price = 160000,
		UnitCost = 6,
		UnitPrice = 50,
		Sales = 8,
		Upkeep = 56,
	},
	Garage = {
		Name = "Repair garage",
		Icon = "🔧",
		Units = "car parts",
		Price = 180000,
		UnitCost = 80,
		UnitPrice = 213,
		Sales = 3,
		Upkeep = 66,
	},
	GasStation = {
		Name = "Gas station",
		Icon = "⛽",
		Units = "fill-ups",
		Price = 240000,
		UnitCost = 30,
		UnitPrice = 57,
		Sales = 20,
		Upkeep = 96,
	},
	Electronics = {
		Name = "Electronics store",
		Icon = "💻",
		Units = "gadgets",
		Price = 260000,
		UnitCost = 260,
		UnitPrice = 453,
		Sales = 3,
		Upkeep = 98,
	},
	Warehouse = {
		Name = "Warehouse",
		Icon = "📦",
		Units = "shipments",
		Price = 300000,
		UnitCost = 200,
		UnitPrice = 370,
		Sales = 4,
		Upkeep = 125,
	},
	Jewelry = {
		Name = "Jewelry store",
		Icon = "💎",
		Units = "pieces",
		Price = 380000,
		UnitCost = 900,
		UnitPrice = 1750,
		Sales = 1,
		Upkeep = 146,
	},
	Nightclub = {
		Name = "Nightclub",
		Icon = "🎵",
		Units = "drinks",
		Price = 450000,
		UnitCost = 10,
		UnitPrice = 50,
		Sales = 25,
		Upkeep = 167,
	},
} :: { [string]: Kind }

local Module = {}

Module.MaxOwned = 5
Module.SaleShare = 0.7

local function define(
	name: string,
	area: string,
	kindId: string,
	buildingId: string
): BusinessRules.Business
	local kind = KINDS[kindId]
	return {
		Name = name,
		Area = area,
		Kind = kind.Name,
		Icon = kind.Icon,
		Units = kind.Units,
		BuildingId = buildingId,
		Price = kind.Price,
		UnitCost = kind.UnitCost,
		UnitPrice = kind.UnitPrice,
		Sales = kind.Sales,
		Upkeep = kind.Upkeep,
	}
end

const COMMERCIAL = "Commercial District"

-- The keys are saved with players. Never rename or reuse one.
Module.Businesses = {
	CleanLine = define("Clean Line Barbers", "Southside", "Barber", "SOU-047"),
	CornerStop = define("Corner Stop", COMMERCIAL, "Convenience", "COM-13"),
	SunsetMart = define("Sunset Mini Mart", COMMERCIAL, "Convenience", "COM-33"),
	HalyardCoffee = define("Halyard Coffee", "Marina District", "Cafe", "MAR-015"),
	FreshHarbor = define("Fresh Harbor Market", COMMERCIAL, "Market", "COM-07"),
	TonysSlice = define("Tony's Slice House", COMMERCIAL, "Restaurant", "COM-09"),
	LaPalma = define("La Palma Taqueria", COMMERCIAL, "Restaurant", "COM-26"),
	Coastline = define("Coastline Clothing", COMMERCIAL, "Clothing", "COM-02"),
	SecondWave = define("Second Wave Thrift", COMMERCIAL, "Clothing", "COM-24"),
	Ironworks = define("Ironworks Gym", COMMERCIAL, "Gym", "COM-25"),
	SalsTires = define("Sal's Tire Shop", "Southside", "Garage", "SOU-016"),
	SunrayFuel = define("Sunray Fuel", COMMERCIAL, "GasStation", "COM-08"),
	CircuitHouse = define("Circuit House", COMMERCIAL, "Electronics", "COM-05"),
	Harborline = define("Harborline Logistics", "Port", "Warehouse", "IND-001"),
	Aurelia = define("Aurelia Jewelers", COMMERCIAL, "Jewelry", "COM-04"),
	ClubMirage = define("Club Mirage", COMMERCIAL, "Nightclub", "COM-20"),
	ClubVoltaje = define("Club Voltaje", "Solmare Beach", "Nightclub", "BCH-023"),
} :: { [string]: BusinessRules.Business? }

function Module.findByName(name: string): string?
	for id, business in Module.Businesses :: { [string]: BusinessRules.Business } do
		if business.Name == name then
			return id
		end
	end
	return nil
end

return Module

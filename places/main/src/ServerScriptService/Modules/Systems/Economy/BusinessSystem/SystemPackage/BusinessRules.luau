--!strict

-- What a company can hold, sell, and do, worked out the same way on both sides.

-- A Stocker orders and hauls stock. A Manager also opens, closes, upgrades, and sets prices.
export type Role = "Stocker" | "Manager"
export type Upgrade = "Storage" | "Customers" | "Savings"
export type Entry = { Time: number, Text: string, Amount: number }
-- Stock on its way. Hauler is the user id of the player who is bringing it themselves.
export type Delivery = { Units: number, ArrivesAt: number, Hauler: number? }
-- One saved business. Revenue and Expenses are since it was bought.
export type Company = {
	AcquiredAt: number,
	IsClosed: boolean?,
	Stock: number,
	-- Money the business has made that its owner hasn't collected.
	Till: number,
	Revenue: number,
	Expenses: number,
	-- Newest last.
	Records: { Entry },
	-- By user id.
	Staff: { [string]: { Name: string, Role: Role } }?,
	Upgrades: { [string]: number }?,
	Deliveries: { Delivery }?,
	-- Steps above or below the usual prices. Missing means the usual ones.
	PriceLevel: number?,
}
-- Sales and Upkeep are for each minute that it is open.
export type Business = {
	Name: string,
	Price: number,
	UnitCost: number,
	UnitPrice: number,
	Sales: number,
	Upkeep: number,
	[string]: any,
}

-- A full stock lasts this long before upgrades.
const STOCK_MINUTES = 60
const STEPS = { Storage = 0.5, Customers = 0.2, Savings = 0.2 } :: { [string]: number }
-- Each level's price, as a share of what the business costs.
const LEVEL_PRICES = { 0.08, 0.16, 0.3 }
-- Each price level changes prices by this share.
const PRICE_STEP = 0.1
-- How many of the usual customers come at each price level. Every choice has to cost
-- something: cheap stock runs out faster, and high prices lose more sales than they gain.
const DEMAND = { [-2] = 1.3, [-1] = 1.15, [0] = 1, [1] = 0.87, [2] = 0.74 } :: { [number]: number }
-- What someone who hauls stock earns, as a share of what it cost.
const HAUL_SHARE, MAX_HAUL_PAY = 0.2, 2500

local Module = {}

Module.MaxLevel = #LEVEL_PRICES
Module.MaxStaff = 6
Module.MaxPriceLevel = 2

function Module.isUpgrade(value: unknown): boolean
	return typeof(value) == "string" and STEPS[value] ~= nil
end

function Module.getLevel(company: Company, upgrade: Upgrade): number
	return company.Upgrades and company.Upgrades[upgrade] or 0
end

function Module.getCapacity(business: Business, company: Company): number
	local growth = 1 + STEPS.Storage * Module.getLevel(company, "Storage")
	return math.round(business.Sales * STOCK_MINUTES * growth)
end

function Module.isPriceLevel(value: unknown): boolean
	return typeof(value) == "number" and DEMAND[value] ~= nil
end

-- What the company asks for something that usually sells for this much.
function Module.getPrice(company: Company, usualPrice: number): number
	return math.max(1, math.round(usualPrice * (1 + PRICE_STEP * (company.PriceLevel or 0))))
end

-- Units it sells in a minute while there is stock, on average.
function Module.getSales(business: Business, company: Company): number
	local growth = 1 + STEPS.Customers * Module.getLevel(company, "Customers")
	return business.Sales * growth * DEMAND[company.PriceLevel or 0]
end

function Module.getIncoming(company: Company): number
	local units = 0
	for _, delivery in (company.Deliveries or {}) :: { Delivery } do
		units += delivery.Units
	end
	return units
end

function Module.getHaulPay(business: Business, units: number): number
	return math.min(MAX_HAUL_PAY, math.round(units * business.UnitCost * HAUL_SHARE))
end

-- What it costs to keep open for a minute.
function Module.getUpkeep(business: Business, company: Company): number
	local share = 1 - STEPS.Savings * Module.getLevel(company, "Savings")
	return math.round(business.Upkeep * share)
end

-- The price of the next level, or nil when there is none.
function Module.getUpgradePrice(business: Business, company: Company, upgrade: Upgrade): number?
	local share = LEVEL_PRICES[Module.getLevel(company, upgrade) + 1]
	return share and math.round(business.Price * share)
end

-- The units in an order for this share of a full stock, as far as they fit.
function Module.getOrder(business: Business, company: Company, share: number): number
	local capacity = Module.getCapacity(business, company)
	local room = capacity - company.Stock - Module.getIncoming(company)
	return math.clamp(room, 0, math.ceil(capacity * share))
end

return Module

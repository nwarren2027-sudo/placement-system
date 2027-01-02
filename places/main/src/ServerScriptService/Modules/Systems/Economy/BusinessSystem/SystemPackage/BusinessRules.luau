--!strict

-- What a company can hold, sell, and do, worked out the same way on both sides.

-- A Stocker orders stock. A Manager also opens, closes, and upgrades.
export type Role = "Stocker" | "Manager"
export type Upgrade = "Storage" | "Customers" | "Savings"
export type Entry = { Time: number, Text: string, Amount: number }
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

local Module = {}

Module.MaxLevel = #LEVEL_PRICES
Module.MaxStaff = 6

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

-- Units it sells in a minute while there is stock.
function Module.getSales(business: Business, company: Company): number
	local growth = 1 + STEPS.Customers * Module.getLevel(company, "Customers")
	return math.round(business.Sales * growth)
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
	return math.clamp(capacity - company.Stock, 0, math.ceil(capacity * share))
end

return Module

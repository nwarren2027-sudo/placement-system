--!strict

export type Job = {
	Name: string,
	Icon: string,
	Description: string,
	-- For one whole run, in cash.
	Pay: number,
	-- Shown in place of Pay when each run pays its own amount.
	PayText: string?,
	-- Extra for a run done in good time.
	Tip: number?,
	-- The vehicle lent for the shift, if any.
	Vehicle: string?,
	Order: number,
	-- Not listed on boards. Someone else gives this work out.
	IsSecret: boolean?,
}

local Module = {}

Module.Jobs = {
	Delivery = {
		Name = "Delivery Driver",
		Icon = "📦",
		Description = "Load a van, then drop parcels at people's doors.",
		Pay = 1800,
		Vehicle = "Van",
		Order = 1,
	},
	Taxi = {
		Name = "Taxi Driver",
		Icon = "🚕",
		Description = "Pick people up and drive them across town.",
		Pay = 1700,
		Tip = 300,
		Vehicle = "Taxi",
		Order = 2,
	},
	Mechanic = {
		Name = "Mechanic",
		Icon = "🔧",
		Description = "Fetch parts and fix a car that broke down.",
		Pay = 1900,
		Vehicle = "Van",
		Order = 3,
	},
	ShopWorker = {
		Name = "Shop Worker",
		Icon = "🛒",
		Description = "Carry stock from the back room to the shelves.",
		Pay = 1500,
		Vehicle = "Compact",
		Order = 4,
	},
	Cook = {
		Name = "Cook",
		Icon = "🍳",
		Description = "Take orders, cook them, and serve the tables.",
		Pay = 1600,
		Vehicle = "Compact",
		Order = 5,
	},
	FoodCourier = {
		Name = "Food Courier",
		Icon = "🍔",
		Description = "Bring hot meals to homes before they cool.",
		Pay = 1500,
		Tip = 300,
		Vehicle = "Compact",
		Order = 6,
	},
	DockWorker = {
		Name = "Dock Worker",
		Icon = "⚓",
		Description = "Load crates onto a truck at the port.",
		Pay = 1800,
		Vehicle = "Pickup",
		Order = 7,
	},
	Fisher = {
		Name = "Fisher",
		Icon = "🎣",
		Description = "Catch fish off a pier and sell them to a kitchen.",
		Pay = 1600,
		Vehicle = "Pickup",
		Order = 8,
	},
	Mail = {
		Name = "Mail Carrier",
		Icon = "✉",
		Description = "Walk a street and fill its mailboxes.",
		Pay = 1400,
		Vehicle = "Van",
		Order = 9,
	},
	Cleaner = {
		Name = "Street Cleaner",
		Icon = "🧹",
		Description = "Pick up litter and throw it in a dumpster.",
		Pay = 1400,
		Vehicle = "Pickup",
		Order = 10,
	},
	Supply = {
		Name = "Supply Driver",
		Icon = "🚚",
		Description = "Bring a business the stock you chose to haul.",
		Pay = 0,
		PayText = "20% of its cost",
		Vehicle = "Van",
		Order = 11,
	},
	Pickup = {
		Name = "Quiet Pickup",
		Icon = "🌙",
		Description = "Find what a contact had hidden around town.",
		Pay = 0,
		PayText = "Paid in goods",
		Order = 12,
		IsSecret = true,
	},
	Getaway = {
		Name = "Getaway",
		Icon = "🎭",
		Description = "Hide the loot from a robbery.",
		Pay = 0,
		Order = 13,
		IsSecret = true,
	},
	PrisonDuty = {
		Name = "Prison Duty",
		Icon = "🧹",
		Description = "Help out in the prison to leave sooner.",
		Pay = 0,
		PayText = "30 seconds off",
		Order = 14,
		IsSecret = true,
	},
} :: { [string]: Job? }

-- Every job, in the order boards list them.
function Module.getSorted(): { { Id: string, Job: Job } }
	local list = {}
	for id, job in Module.Jobs :: { [string]: Job } do
		if not job.IsSecret then
			table.insert(list, { Id = id, Job = job })
		end
	end
	table.sort(list, function(first, second)
		return first.Job.Order < second.Job.Order
	end)
	return list
end

return Module

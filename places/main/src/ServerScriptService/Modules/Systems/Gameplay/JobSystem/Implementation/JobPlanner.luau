--!strict

--[[
	Makes up a run of each job from what is near the player.
]]

const BusinessCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Economy/BusinessSystem/Implementation/BusinessCatalog"
)
const BusinessServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/BusinessSystem/SystemPackage/BusinessServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const JobCatalog = require("./JobCatalog")
const JobServerService = require("../SystemPackage/JobServerService")
const JobSites = require("./JobSites")
const MapData = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/Implementation/MapData"
)
const MapMath = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/MapMath"
)
const ParkingStalls = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/GarageSystem/SystemPackage/ParkingStalls"
)

type Step = JobServerService.Step
type Run = { Steps: { Step }, Props: { JobServerService.Prop }? }
type Spot = { Target: PVInstance, Position: Vector3 }

const PASSENGERS = { "Maya", "Luis", "Priya", "Owen", "Keiko", "Andre", "Sofia", "Theo" }
const PASSENGER_LOOKS = 4
-- Cars that break down.
const BROKEN_CARS = { "CarSmall", "CarMedium", "Sedan", "CarBlue" }
-- What a tip allows for: average speed in studs per second, and time at each stop.
const TIP_SPEED, TIP_STOP_SECONDS = 42, 16
const DOORS, MAILBOXES, LITTER, CRATES, SHELVES, ORDERS, FARES, CATCHES = 4, 7, 7, 5, 5, 3, 3, 5
const MEALS, STASHES = 3, 3
-- How far loot is carried, and the time for it: on foot for a while, then faster.
const GETAWAY_NEAR, GETAWAY_FAR, GETAWAY_SECONDS, GETAWAY_SPEED = 450, 1100, 60, 14
const CRATE_DISTANCE = 130

local Module = {}

local random = Random.new()
local loadingTrucks = {} :: { PVInstance }

local function getArea(position: Vector3): string
	return MapMath.getAreaName(MapData, Vector2.new(position.X, position.Z)) or "the waterfront"
end

--[[
	A random spot between two distances away that isn't taken, or the closest one past
	the nearer distance when there is none. Takes it.
]]
local function take(
	targets: { PVInstance },
	from: Vector3,
	near: number,
	far: number,
	taken: { [PVInstance]: boolean? }
): Spot?
	local choices = {} :: { { Target: PVInstance, Distance: number } }
	for _, target in targets do
		const distance = (target:GetPivot().Position - from).Magnitude
		if distance >= near and not taken[target] then
			table.insert(choices, { Target = target, Distance = distance })
		end
	end
	random:Shuffle(choices)
	table.sort(choices, function(first, second)
		return first.Distance < second.Distance
	end)
	local inRange = 0
	for index, choice in choices do
		if choice.Distance <= far then
			inRange = index
		end
	end
	-- Random within range, then outward. Many spots turn out to have nowhere to stand.
	while #choices > 0 do
		const index = if inRange > 0 then random:NextInteger(1, inRange) else 1
		inRange -= 1
		const target = table.remove(choices, index) :: { Target: PVInstance, Distance: number }
		const stand = JobSites.getStand(target.Target)
		if stand then
			taken[target.Target] = true
			return { Target = target.Target, Position = stand }
		end
	end
	return nil
end

-- A building near the player that has every kind of spot listed.
local function takeSite(
	kind: "Restaurant" | "Store",
	from: Vector3,
	needed: { [string]: number }
): JobSites.Site?
	local sites = {}
	for _, site in JobSites.getSites(kind) do
		local isReady = true
		for spotKind, count in needed do
			local usable = 0
			const targets: { PVInstance } = site.Spots[spotKind] or {}
			for _, target in targets do
				usable += if usable < count and JobSites.getStand(target) then 1 else 0
			end
			isReady = isReady and usable >= count
		end
		if isReady then
			table.insert(sites, site)
		end
	end
	table.sort(sites, function(first, second)
		return (first.Position - from).Magnitude < (second.Position - from).Magnitude
	end)
	return sites[random:NextInteger(1, math.max(math.min(#sites, 3), 1))]
end

local function getTipSeconds(from: Vector3, steps: { Step }): number
	local seconds = 0
	for _, step in steps do
		seconds += (step.Position - from).Magnitude / TIP_SPEED + TIP_STOP_SECONDS
		from = step.Position
	end
	return math.ceil(seconds)
end

-- One Use step at each of a chain of spots, each near the one before it.
local function addRound(
	steps: { Step },
	targets: { PVInstance },
	from: Vector3,
	range: { Near: number, Far: number, FirstFar: number },
	count: number,
	create: (index: number, spot: Spot) -> Step
): Vector3?
	local taken = {}
	for index = 1, count do
		const far = if index == 1 then range.FirstFar else range.Far
		const spot = take(targets, from, range.Near, far, taken)
		if not spot then
			return nil
		end
		table.insert(steps, create(index, spot))
		from = spot.Position
	end
	return from
end

local function planDelivery(from: Vector3): Run?
	const depot = take(JobSites.getSpots("Freight"), from, 0, 1800, {})
	if not depot then
		return nil
	end
	local steps: { Step } = {
		{
			Kind = "Use",
			Text = "Load the parcels into your van",
			Place = `Warehouse, {getArea(depot.Position)}`,
			Position = depot.Position,
			Action = "Load parcels",
			Seconds = 4,
		},
	}
	const range = { Near = 120, Far = 700, FirstFar = 1600 }
	const last = addRound(
		steps,
		JobSites.getSpots("Door"),
		depot.Position,
		range,
		DOORS,
		function(index, spot)
			return {
				Kind = "Use",
				Text = `Deliver parcel {index} of {DOORS} to the front door`,
				Place = `Home, {getArea(spot.Position)}`,
				Position = spot.Position,
				Action = "Leave parcel",
				Seconds = 1,
				Carry = "Parcel",
			}
		end
	)
	return if last then { Steps = steps } else nil
end

local function planTaxi(from: Vector3): Run?
	local steps = {} :: { Step }
	local taken = {}
	for _ = 1, FARES do
		const pickup = take(JobSites.getSpots("BusStop"), from, 60, 700, taken)
		const dropoff = pickup
			and take(JobSites.getSpots("BusStop"), pickup.Position, 500, 1500, taken)
		if not pickup or not dropoff then
			return nil
		end
		const name = PASSENGERS[random:NextInteger(1, #PASSENGERS)]
		const look = random:NextInteger(1, PASSENGER_LOOKS)
		table.insert(steps, {
			Kind = "Drive",
			Text = `Pick up {name}. Stop beside the bus stop`,
			Place = `{name}, {getArea(pickup.Position)}`,
			Position = pickup.Position,
			Rider = { Name = name, Look = look, IsAboard = false },
		})
		table.insert(steps, {
			Kind = "Drive",
			Text = `Drive {name} to {getArea(dropoff.Position)} and stop`,
			Place = `Drop off {name}`,
			Position = dropoff.Position,
			Rider = { Name = name, Look = look, IsAboard = true },
		})
		from = dropoff.Position
	end
	return { Steps = steps }
end

local function planMechanic(from: Vector3): Run?
	const parts = take(JobSites.getSpots("Service"), from, 0, 1500, {})
	if not parts then
		return nil
	end
	local lots = {} :: { Instance }
	for _, kiosk in InteractionServerService:GetTargets("Garage") do
		table.insert(lots, kiosk.Parent :: Instance)
	end
	local stall, stallDistance = nil :: CFrame?, math.huge
	for _, lot in lots do
		const surface = lot:FindFirstChild("Surface") :: BasePart
		-- Some variety, without sending anyone across the whole map.
		const distance = (surface.Position - parts.Position).Magnitude * random:NextNumber(0.6, 1.4)
		if distance < stallDistance then
			const near = surface.CFrame
				* Vector3.new(0, 0, surface.Size.Z * random:NextNumber(-0.5, 0.5))
			const free = ParkingStalls.find(lot, near)
			if free then
				stall, stallDistance = free, distance
			end
		end
	end
	if not stall then
		return nil
	end
	const place = `Broken car, {getArea(stall.Position)}`
	local function fix(
		offset: Vector3,
		text: string,
		action: string,
		seconds: number,
		carry: string?
	)
		return {
			Kind = "Use",
			Text = text,
			Place = place,
			Position = stall * (offset + Vector3.yAxis * 3),
			Action = action,
			Seconds = seconds,
			Carry = carry,
		} :: Step
	end
	const front, side = Vector3.new(0, 0, -10.5), 5.2
	return {
		Props = {
			{
				Model = BROKEN_CARS[random:NextInteger(1, #BROKEN_CARS)],
				Frame = stall,
				LastStep = 6,
				IsSmoking = true,
			},
		},
		Steps = {
			{
				Kind = "Use",
				Text = "Collect spare parts at the car service stand",
				Place = `Car service, {getArea(parts.Position)}`,
				Position = parts.Position,
				Action = "Collect parts",
				Seconds = 3,
			},
			fix(front, "Look under the hood", "Check engine", 4, "Parts"),
			fix(Vector3.new(side, 0, -5), "Change the front tire", "Change tire", 5, "Parts"),
			fix(Vector3.new(side, 0, 5), "Change the rear tire", "Change tire", 5, "Parts"),
			fix(front, "Put in the new engine parts", "Fix engine", 6, "Parts"),
			fix(Vector3.new(-side, 0, 0), "Start the car to test it", "Test car", 3),
		},
	}
end

local function planShopWorker(from: Vector3): Run?
	const site = takeSite("Store", from, { Stock = 1, Shelf = SHELVES, Counter = 1 })
	if not site then
		return nil
	end
	local steps = {} :: { Step }
	local taken = {}
	for index = 1, SHELVES do
		const stock = take(site.Spots.Stock or {}, site.Position, 0, 200, {}) :: Spot
		const shelf = take(site.Spots.Shelf or {}, stock.Position, 0, 200, taken) :: Spot
		table.insert(steps, {
			Kind = "Use",
			Text = `Get box {index} of {SHELVES} from the back room`,
			Place = site.Name,
			Position = stock.Position,
			Action = "Take a box",
			Seconds = 1.5,
		})
		table.insert(steps, {
			Kind = "Use",
			Text = "Fill the marked shelf",
			Place = site.Name,
			Position = shelf.Position,
			Action = "Stock shelf",
			Seconds = 4,
			Carry = "Parcel",
		})
	end
	const counter = take(site.Spots.Counter or {}, site.Position, 0, 200, {}) :: Spot
	table.insert(steps, {
		Kind = "Use",
		Text = "Serve the customers at the register",
		Place = site.Name,
		Position = counter.Position,
		Action = "Ring up sales",
		Seconds = 8,
	})
	return { Steps = steps }
end

local function planCook(from: Vector3): Run?
	const site = takeSite("Restaurant", from, { Counter = 1, Stock = 1, Stove = 1, Table = ORDERS })
	if not site then
		return nil
	end
	local steps = {} :: { Step }
	local taken = {}
	local function add(kind: string, text: string, action: string, seconds: number, carry: string?)
		const spot = take(
			site.Spots[kind] or {},
			site.Position,
			0,
			200,
			if kind == "Table" then taken else {}
		) :: Spot
		table.insert(steps, {
			Kind = "Use",
			Text = text,
			Place = site.Name,
			Position = spot.Position,
			Action = action,
			Seconds = seconds,
			Carry = carry,
		})
	end
	for index = 1, ORDERS do
		add("Counter", `Take order {index} of {ORDERS} at the register`, "Take order", 2)
		add("Stock", "Get the ingredients", "Take food", 1.5)
		add("Stove", "Cook the meal", "Cook", 8, "Groceries")
		add("Table", "Serve the marked table", "Serve", 1.5, "Meal")
	end
	return { Steps = steps }
end

local function planFoodCourier(from: Vector3): Run?
	const site = takeSite("Restaurant", from, { Counter = 1 })
	const counter = site and take(site.Spots.Counter or {}, site.Position, 0, 200, {})
	if not site or not counter then
		return nil
	end
	local steps: { Step } = {
		{
			Kind = "Use",
			Text = "Pick up the meals at the counter",
			Place = site.Name,
			Position = counter.Position,
			Action = "Take meals",
			Seconds = 2,
		},
	}
	const range = { Near = 150, Far = 800, FirstFar = 1200 }
	const last = addRound(
		steps,
		JobSites.getSpots("Door"),
		counter.Position,
		range,
		MEALS,
		function(index, spot)
			return {
				Kind = "Use",
				Text = `Bring meal {index} of {MEALS} to the front door`,
				Place = `Home, {getArea(spot.Position)}`,
				Position = spot.Position,
				Action = "Hand over meal",
				Seconds = 1,
				Carry = "Meal",
			}
		end
	)
	return if last then { Steps = steps } else nil
end

-- Trucks with enough crates around them to fill a run. They stay put, so they are found once.
local function getTrucks(): { PVInstance }
	if #loadingTrucks == 0 then
		for _, truck in JobSites.getSpots("Truck") do
			local near = 0
			for _, crate in JobSites.getSpots("Crate") do
				const distance = (crate:GetPivot().Position - truck:GetPivot().Position).Magnitude
				near += if distance <= CRATE_DISTANCE and JobSites.getStand(crate) then 1 else 0
			end
			if near >= CRATES then
				table.insert(loadingTrucks, truck)
			end
		end
	end
	return loadingTrucks
end

local function planDockWorker(from: Vector3): Run?
	const truck = take(getTrucks(), from, 0, 2600, {})
	if not truck then
		return nil
	end
	local steps = {} :: { Step }
	local taken = {}
	for index = 1, CRATES do
		const crate = take(
			JobSites.getSpots("Crate"),
			truck.Target:GetPivot().Position,
			0,
			CRATE_DISTANCE,
			taken
		)
		if not crate then
			return nil
		end
		table.insert(steps, {
			Kind = "Use",
			Text = `Pick up crate {index} of {CRATES}`,
			Place = `Cargo, {getArea(crate.Position)}`,
			Position = crate.Position,
			Action = "Lift crate",
			Seconds = 2,
		})
		table.insert(steps, {
			Kind = "Use",
			Text = "Load it onto the truck",
			Place = `Truck, {getArea(truck.Position)}`,
			Position = truck.Position,
			Action = "Load crate",
			Seconds = 2,
			Carry = "Crate",
		})
	end
	return { Steps = steps }
end

local function planFisher(from: Vector3): Run?
	const pier = take(JobSites.getSpots("Pier"), from, 0, 1800, {})
	const site = pier and takeSite("Restaurant", pier.Position, { Counter = 1 })
	const counter = site and take(site.Spots.Counter or {}, site.Position, 0, 200, {})
	if not pier or not site or not counter then
		return nil
	end
	local steps = {} :: { Step }
	for index = 1, CATCHES do
		table.insert(steps, {
			Kind = "Fish",
			Text = `Catch fish {index} of {CATCHES}`,
			Place = `Pier, {getArea(pier.Position)}`,
			Position = pier.Position,
			Action = "Cast",
			Carry = "FishingRod",
		})
	end
	table.insert(steps, {
		Kind = "Use",
		Text = `Sell the fish at {site.Name}`,
		Place = site.Name,
		Position = counter.Position,
		Action = "Sell fish",
		Seconds = 2,
		Carry = "Groceries",
	})
	return { Steps = steps }
end

local function planMail(from: Vector3): Run?
	local steps = {} :: { Step }
	const range = { Near = 25, Far = 220, FirstFar = 900 }
	const last = addRound(
		steps,
		JobSites.getSpots("Mailbox"),
		from,
		range,
		MAILBOXES,
		function(index, spot)
			return {
				Kind = "Use",
				Text = `Fill mailbox {index} of {MAILBOXES}`,
				Place = `Mailbox, {getArea(spot.Position)}`,
				Position = spot.Position,
				Action = "Put in mail",
				Seconds = 1.5,
				Carry = "Mail",
			}
		end
	)
	return if last then { Steps = steps } else nil
end

local function planCleaner(from: Vector3): Run?
	local steps = {} :: { Step }
	local props = {} :: { JobServerService.Prop }
	const range = { Near = 25, Far = 140, FirstFar = 700 }
	const last = addRound(
		steps,
		JobSites.getSpots("Bench"),
		from,
		range,
		LITTER,
		function(index, spot)
			const turn = CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
			table.insert(props, {
				Model = `TrashBag{({ "A", "B", "C" })[random:NextInteger(1, 3)]}`,
				Frame = CFrame.new(spot.Position - Vector3.yAxis * 3) * turn,
				LastStep = index,
			})
			return {
				Kind = "Use",
				Text = `Pick up litter {index} of {LITTER}`,
				Place = `Litter, {getArea(spot.Position)}`,
				Position = spot.Position,
				Action = "Pick up",
				Seconds = 1,
				Carry = if index > 1 then "Trash" else nil,
			}
		end
	)
	const dumpster = last and take(JobSites.getSpots("Dumpster"), last, 0, 300, {})
	if not dumpster then
		return nil
	end
	table.insert(steps, {
		Kind = "Use",
		Text = "Throw it all in the dumpster",
		Place = `Dumpster, {getArea(dumpster.Position)}`,
		Position = dumpster.Position,
		Action = "Throw away",
		Seconds = 2,
		Carry = "Trash",
	})
	return { Steps = steps, Props = props }
end

-- Stock from a warehouse to the business that waits for it.
local function createSupplyPlan(player: Player, from: Vector3): (JobServerService.Plan?, string?)
	const haul = BusinessServerService:GetHaul(player)
	const business = haul and BusinessCatalog.Businesses[haul.BusinessId]
	if not haul or not business then
		return nil, "Order stock at a business first, then choose to bring it yourself."
	end
	local stand = nil :: Vector3?
	for _, target in InteractionServerService:GetTargets("Business") do
		if target:GetAttribute("Business") == haul.BusinessId then
			stand = JobSites.getStand(target)
		end
	end
	const depot = take(JobSites.getSpots("Freight"), from, 0, 1800, {})
	if not stand or not depot then
		return nil, nil
	end
	return {
		Pay = haul.Pay,
		Finish = function()
			return BusinessServerService:FinishHaul(player)
		end,
		Steps = {
			{
				Kind = "Use",
				Text = `Load {haul.Units} {business.Units} into your van`,
				Place = `Warehouse, {getArea(depot.Position)}`,
				Position = depot.Position,
				Action = "Load stock",
				Seconds = 5,
			},
			{
				Kind = "Use",
				Text = `Carry the stock to the stand at {business.Name}`,
				Place = business.Name,
				Position = stand,
				Action = "Unload stock",
				Seconds = 5,
				Carry = "Crate",
			},
		},
	},
		nil
end

-- Hidden things in the streets around a contact, who gets to know when all are found.
function Module.createPickupPlan(from: Vector3, onFinished: () -> boolean): JobServerService.Plan?
	local steps = {} :: { Step }
	-- Some districts have too few dumpsters for a run that stays close.
	const targets = table.clone(JobSites.getSpots("Dumpster"))
	for _, bench in JobSites.getSpots("Bench") do
		table.insert(targets, bench)
	end
	const range = { Near = 90, Far = 500, FirstFar = 700 }
	const last = addRound(steps, targets, from, range, STASHES, function(index, spot)
		return {
			Kind = "Use",
			Text = `Search for stash {index} of {STASHES}`,
			Place = `Stash, {getArea(spot.Position)}`,
			Position = spot.Position,
			Action = "Search",
			Seconds = 4,
		}
	end)
	return if last then { Steps = steps, Pay = 0, Finish = onFinished } else nil
end

-- Somewhere to hide loot, and not much time to reach it. onEnded gets whether it was hidden.
function Module.createGetawayPlan(
	from: Vector3,
	loot: number,
	onEnded: (isDone: boolean) -> ()
): JobServerService.Plan?
	const targets = table.clone(JobSites.getSpots("Dumpster"))
	for _, bench in JobSites.getSpots("Bench") do
		table.insert(targets, bench)
	end
	const spot = take(targets, from, GETAWAY_NEAR, GETAWAY_FAR, {})
	if not spot then
		return nil
	end
	local isDone = false
	return {
		Steps = {
			{
				Kind = "Use",
				Text = "Get away and hide the loot",
				Place = `Hiding place, {getArea(spot.Position)}`,
				Position = spot.Position,
				Action = "Hide the loot",
				Seconds = 3,
				Carry = "Loot",
			},
		},
		Pay = loot,
		LimitSeconds = math.ceil(
			GETAWAY_SECONDS + (spot.Position - from).Magnitude / GETAWAY_SPEED
		),
		LostText = "🎭 You didn't get away with the loot.",
		Finish = function()
			isDone = true
			return true
		end,
		Ended = function()
			onEnded(isDone)
		end,
	}
end

const PLANS = {
	Cleaner = planCleaner,
	Cook = planCook,
	Delivery = planDelivery,
	DockWorker = planDockWorker,
	Fisher = planFisher,
	FoodCourier = planFoodCourier,
	Mail = planMail,
	Mechanic = planMechanic,
	ShopWorker = planShopWorker,
	Taxi = planTaxi,
} :: { [string]: ((from: Vector3) -> Run?)? }

-- A new run of the job, or nil when the job doesn't exist or there is nothing to do near here.
function Module.createPlan(
	player: Player,
	jobId: string,
	from: Vector3
): (JobServerService.Plan?, string?)
	if jobId == "Supply" then
		return createSupplyPlan(player, from)
	end
	const job = JobCatalog.Jobs[jobId]
	const plan = PLANS[jobId]
	const run = plan and plan(from)
	if not job or not run then
		return nil, nil
	end
	return {
		Steps = run.Steps,
		Props = run.Props,
		Pay = job.Pay,
		Tip = job.Tip,
		TipSeconds = if job.Tip then getTipSeconds(from, run.Steps) else nil,
	},
		nil
end

return Module

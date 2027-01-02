--!strict

--[[
	The businesses players own. Like a home, each address can belong to many players at
	once, and everyone runs a company of their own there. It trades only while its owner
	is in the game.
]]

const Players = game:GetService("Players")

const BusinessNetwork = require("./BusinessNetwork")
const BusinessRules = require("./BusinessRules")
const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")

type Business = BusinessRules.Business
type Company = BusinessRules.Company
type Role = BusinessRules.Role
-- What a shopper gets at an address that players own.
export type Offer = { OwnerId: number, OwnerName: string, Company: Company }
-- Stock that a player is bringing to a company.
export type Haul = { BusinessId: string, OwnerId: number, Units: number, Pay: number }
export type Owned = { [string]: Company? }
export type Config = {
	Businesses: { [string]: Business? },
	MaxOwned: number,
	-- The part of its price that a business sells back for.
	SaleShare: number,
	-- The player's saved companies, or nil while they can't be changed.
	GetOwned: (player: Player) -> Owned?,
	-- Charges the player and calls deliver, both or neither.
	Purchase: (
		player: Player,
		price: number,
		text: string,
		deliver: () -> (boolean, string?)
	) -> (boolean, string?),
	-- Pays the player. Returns false when it can't.
	Grant: (player: Player, amount: number, text: string) -> boolean,
	Notify: (player: Player, message: string) -> (),
	-- Called after a player's companies change, other than by trading.
	OnChanged: (player: Player) -> (),
}
type Access = { Owner: Player, Business: Business, Company: Company, Role: "Owner" | Role }

const TRADE_SECONDS = 60
const OFFICE_DISTANCE = 16
const MAX_RECORDS = 20
-- Records that come often share one line for this many seconds.
const RECORD_SECONDS = 3600
-- Part of a full stock: what a new business comes with, and the sizes of an order.
const STARTER_SHARE = 0.25
const ORDER_SHARES = { [0.25] = true, [1] = true } :: { [number]: boolean? }
const SALES_TEXT, UPKEEP_TEXT, COUNTER_TEXT = "Sales", "Running costs", "Sold to players"
const SHARED_RECORDS = { [SALES_TEXT] = true, [UPKEEP_TEXT] = true, [COUNTER_TEXT] = true } :: {
	[string]: boolean?,
}
const DELIVERY_SECONDS = 60
const MAX_DELIVERIES = 4
-- A truck brings the stock after this long when a player who said they would hasn't.
const HAUL_SECONDS = 20 * 60
const TOO_FAR = "You're too far from the business stand."
const NOT_ALLOWED = "Your role here doesn't allow that."

local Module = {}

local config = nil :: Config?
local residents = {} :: { [number]: Player? }
local visits = {} :: { [Player]: { Id: string, Position: Vector3 }? }
local limiter = RateLimiter.new(10)
local random = Random.new()

local function getConfig(): Config
	if not config then
		error("BusinessServerService:Configure must be called first")
	end
	return config
end

local function getCompany(player: Player, businessId: string): Company?
	local owned = getConfig().GetOwned(player)
	return owned and owned[businessId]
end

local function getOwned(player: Player): { [string]: Company }
	return (getConfig().GetOwned(player) or {}) :: { [string]: Company }
end

--[[
	Sets where companies are saved and how money moves. Call it once, from a setup's Init.
]]
function Module:Configure(newConfig: Config)
	config = newConfig
end

-- Sends the player their companies and those they work for. Call it once their save has loaded.
function Module:Refresh(player: Player)
	residents[player.UserId] = player
	local jobs = {}
	for userId, owner in residents :: { [number]: Player } do
		for id, company in getOwned(owner) do
			local staff = company.Staff and company.Staff[tostring(player.UserId)]
			if staff then
				table.insert(jobs, {
					Id = id,
					OwnerId = userId,
					OwnerName = owner.DisplayName,
					Role = staff.Role,
					Company = company,
				})
			end
		end
	end
	BusinessNetwork.Changed:FireClient(player, getOwned(player), jobs)
end

-- Sends everyone who works for the player the state of their companies.
function Module:RefreshStaff(owner: Player)
	local told = {} :: { [string]: boolean? }
	for _, company in getOwned(owner) do
		for userId in (company.Staff or {}) :: { [string]: any } do
			local worker = residents[tonumber(userId) :: number]
			if worker and not told[userId] then
				told[userId] = true
				Module:Refresh(worker)
			end
		end
	end
end

local function commit(owner: Player)
	getConfig().OnChanged(owner)
	Module:Refresh(owner)
	Module:RefreshStaff(owner)
end

-- Lets the player use this business's stand while they stay near it.
function Module:OpenOffice(player: Player, businessId: string, position: Vector3)
	if not getConfig().Businesses[businessId] then
		return
	end
	visits[player] = { Id = businessId, Position = position }
	BusinessNetwork.Opened:FireClient(player, businessId, position, OFFICE_DISTANCE)
end

local function isAtOffice(player: Player, businessId: string): boolean
	local visit = visits[player]
	return visit ~= nil
		and visit.Id == businessId
		and Reach.isNear(player, visit.Position, OFFICE_DISTANCE)
end

-- What the player may act on: their own company, or one whose owner hired them.
local function getAccess(player: Player, businessId: string, ownerId: number): Access?
	local owner = residents[ownerId]
	local business = getConfig().Businesses[businessId]
	local company = owner and getCompany(owner, businessId)
	if not owner or not business or not company then
		return nil
	end
	if owner == player then
		return { Owner = owner, Business = business, Company = company, Role = "Owner" }
	end
	local staff = company.Staff and company.Staff[tostring(player.UserId)]
	if not staff then
		return nil
	end
	return { Owner = owner, Business = business, Company = company, Role = staff.Role }
end

local function addRecord(company: Company, text: string, amount: number)
	if amount == 0 then
		return
	end
	if amount > 0 then
		company.Revenue += amount
	else
		company.Expenses -= amount
	end
	local now = os.time()
	if SHARED_RECORDS[text] then
		for _, entry in company.Records do
			if entry.Text == text and now - entry.Time < RECORD_SECONDS then
				entry.Amount += amount
				return
			end
		end
	end
	table.insert(company.Records, { Time = now, Text = text, Amount = amount })
	if #company.Records > MAX_RECORDS then
		table.remove(company.Records, 1)
	end
end

--[[
	Pays for something the business needs. The till goes first. When it is short, an
	owner pays all of it themselves, and a worker can't.
]]
local function spend(
	player: Player,
	access: Access,
	cost: number,
	text: string,
	deliver: () -> ()
): (boolean, string?)
	local company = access.Company
	if company.Till >= cost then
		company.Till -= cost
		deliver()
	elseif access.Role == "Owner" then
		local wasPaid, problem = getConfig().Purchase(
			player,
			cost,
			`{text}, {access.Business.Name}`,
			function()
				deliver()
				return true, nil
			end
		)
		if not wasPaid then
			return false, problem
		end
	else
		return false, "There isn't enough in the till for that."
	end
	addRecord(company, text, -cost)
	commit(access.Owner)
	return true, nil
end

-- Buys the business whose stand the player is at. The price is the server's.
function Module:Buy(player: Player, businessId: string): (boolean, string?)
	local settings = getConfig()
	local business = settings.Businesses[businessId]
	if not business or not isAtOffice(player, businessId) then
		return false, TOO_FAR
	end
	local count = 0
	for _ in getOwned(player) do
		count += 1
	end
	if count >= settings.MaxOwned then
		return false, `You can own {settings.MaxOwned} businesses. Sell one first.`
	end
	local wasBought, problem = settings.Purchase(player, business.Price, business.Name, function()
		local owned = settings.GetOwned(player)
		if not owned or owned[businessId] then
			return false, nil
		end
		local company: Company = {
			AcquiredAt = os.time(),
			Stock = 0,
			Till = 0,
			Revenue = 0,
			Expenses = 0,
			Records = {},
		}
		company.Stock = BusinessRules.getOrder(business, company, STARTER_SHARE)
		owned[businessId] = company
		return true, nil
	end)
	if not wasBought then
		return false, problem
	end
	commit(player)
	return true, `{business.Name} is yours, and it's open!`
end

-- Sells the player's business for part of its price, with what is in its till.
function Module:Sell(player: Player, businessId: string): (boolean, string?)
	local settings = getConfig()
	local business = settings.Businesses[businessId]
	local owned = settings.GetOwned(player)
	if not business or not isAtOffice(player, businessId) then
		return false, TOO_FAR
	end
	local company = owned and owned[businessId]
	if not owned or not company then
		return false, nil
	end
	local amount = math.round(business.Price * settings.SaleShare) + company.Till
	if not settings.Grant(player, amount, `Sold {business.Name}`) then
		return false, "You can't carry that much cash. Put some in the bank first."
	end
	owned[businessId] = nil
	commit(player)
	for userId in (company.Staff or {}) :: { [string]: any } do
		local worker = residents[tonumber(userId) :: number]
		if worker then
			Module:Refresh(worker)
		end
	end
	return true, `You sold {business.Name}.`
end

-- Hands the owner what is in the till.
function Module:Collect(player: Player, businessId: string): (boolean, string?)
	local business, company = getConfig().Businesses[businessId], getCompany(player, businessId)
	if not business or not company then
		return false, nil
	end
	if not isAtOffice(player, businessId) then
		return false, TOO_FAR
	end
	local amount = company.Till
	if amount < 1 then
		return false, "The till is empty."
	end
	if not getConfig().Grant(player, amount, `From {business.Name}`) then
		return false, "You can't carry that much cash. Put some in the bank first."
	end
	company.Till = 0
	commit(player)
	return true, nil
end

-- Orders this share of a full stock, or what there is room for. A truck brings it later.
function Module:Order(
	player: Player,
	businessId: string,
	ownerId: number,
	share: number
): (boolean, string?)
	local access = getAccess(player, businessId, ownerId)
	if not access or not ORDER_SHARES[share] then
		return false, nil
	end
	if not isAtOffice(player, businessId) then
		return false, TOO_FAR
	end
	local company = access.Company
	local units = BusinessRules.getOrder(access.Business, company, share)
	if units < 1 then
		return false, "The storage is full."
	end
	if #(company.Deliveries or {}) >= MAX_DELIVERIES then
		return false, "Wait for a delivery to arrive first."
	end
	return spend(player, access, units * access.Business.UnitCost, "Stock", function()
		local deliveries = company.Deliveries or {}
		table.insert(deliveries, { Units = units, ArrivesAt = os.time() + DELIVERY_SECONDS })
		company.Deliveries = deliveries
	end)
end

-- Unloads what has arrived at the player's companies.
function Module:Receive(player: Player)
	local now = os.time()
	local hasArrived = false
	for id, company in getOwned(player) do
		local deliveries: { BusinessRules.Delivery } = company.Deliveries or {}
		for index = #deliveries, 1, -1 do
			local delivery = deliveries[index]
			if delivery.ArrivesAt <= now then
				table.remove(deliveries, index)
				company.Stock += delivery.Units
				hasArrived = true
				local business = getConfig().Businesses[id]
				if business then
					getConfig().Notify(
						player,
						`🚚 {delivery.Units} {business.Units} arrived at {business.Name}.`
					)
				end
			end
		end
		if #deliveries == 0 then
			company.Deliveries = nil
		end
	end
	if hasArrived then
		commit(player)
	end
end

--[[
	Leaves a delivery of this many units for the player to bring themselves, or gives
	the one they already had back to the truck.
]]
function Module:SetHauler(
	player: Player,
	businessId: string,
	ownerId: number,
	units: number
): (boolean, string?)
	local access = getAccess(player, businessId, ownerId)
	if not access then
		return false, nil
	end
	local free = nil :: BusinessRules.Delivery?
	for _, delivery in (access.Company.Deliveries or {}) :: { BusinessRules.Delivery } do
		if delivery.Hauler == player.UserId then
			delivery.Hauler = nil
			delivery.ArrivesAt = os.time() + DELIVERY_SECONDS
			commit(access.Owner)
			return true, "A truck will bring it."
		end
		if not delivery.Hauler and delivery.Units == units then
			free = delivery
		end
	end
	if not free then
		return false, "That delivery is already on its way."
	end
	if Module:GetHaul(player) then
		return false, "Bring the stock you already have waiting first."
	end
	free.Hauler = player.UserId
	free.ArrivesAt = os.time() + HAUL_SECONDS
	commit(access.Owner)
	return true, "Start Supply Driver at a job board to bring it."
end

-- The delivery the player said they would bring, if any, and its place in the company.
local function findHaul(player: Player): (Haul?, Company?, number?)
	for ownerId in residents do
		for id, company in getOwned(residents[ownerId] :: Player) do
			for index, delivery in (company.Deliveries or {}) :: { BusinessRules.Delivery } do
				local business = getConfig().Businesses[id]
				if
					delivery.Hauler == player.UserId
					and business
					and getAccess(player, id, ownerId)
				then
					return {
						BusinessId = id,
						OwnerId = ownerId,
						Units = delivery.Units,
						Pay = BusinessRules.getHaulPay(business, delivery.Units),
					},
						company,
						index
				end
			end
		end
	end
	return nil, nil, nil
end

function Module:GetHaul(player: Player): Haul?
	return (findHaul(player))
end

-- Unloads the stock the player brought. False when it is no longer theirs to bring.
function Module:FinishHaul(player: Player): boolean
	local haul, company, index = findHaul(player)
	if not haul or not company or not index then
		return false
	end
	table.remove(company.Deliveries :: { any }, index)
	company.Stock += haul.Units
	commit(residents[haul.OwnerId] :: Player)
	return true
end

-- Who serves shoppers at this address: the cheapest open company with stock, then the one
-- with the most. Nil when no owner can.
function Module:GetOffer(businessId: string): Offer?
	local best = nil :: Offer?
	for ownerId, owner in residents :: { [number]: Player } do
		local company = getCompany(owner, businessId)
		if not company or company.IsClosed or company.Stock < 1 then
			continue
		end
		local level = company.PriceLevel or 0
		local bestLevel = if best then best.Company.PriceLevel or 0 else math.huge
		if
			not best
			or level < bestLevel
			or (level == bestLevel and company.Stock > best.Company.Stock)
		then
			best = { OwnerId = ownerId, OwnerName = owner.DisplayName, Company = company }
		end
	end
	return best
end

--[[
	Moves goods out of a company's stock and their price into its till, both or neither.
	Call it from the sale that charges the shopper. It never yields.
]]
function Module:SellGoods(
	businessId: string,
	ownerId: number,
	units: number,
	amount: number
): boolean
	local owner = residents[ownerId]
	local company = owner and getCompany(owner, businessId)
	if not owner or not company or company.IsClosed or company.Stock < units then
		return false
	end
	company.Stock -= units
	company.Till += amount
	addRecord(company, COUNTER_TEXT, amount)
	commit(owner)
	return true
end

function Module:SetPriceLevel(
	player: Player,
	businessId: string,
	ownerId: number,
	level: number
): (boolean, string?)
	local access = getAccess(player, businessId, ownerId)
	if not access or not BusinessRules.isPriceLevel(level) then
		return false, nil
	end
	if access.Role == "Stocker" then
		return false, NOT_ALLOWED
	end
	access.Company.PriceLevel = if level == 0 then nil else level
	commit(access.Owner)
	return true, nil
end

function Module:Upgrade(
	player: Player,
	businessId: string,
	ownerId: number,
	upgrade: BusinessRules.Upgrade
): (boolean, string?)
	local access = getAccess(player, businessId, ownerId)
	if not access then
		return false, nil
	end
	if access.Role == "Stocker" then
		return false, NOT_ALLOWED
	end
	if not isAtOffice(player, businessId) then
		return false, TOO_FAR
	end
	local company = access.Company
	local price = BusinessRules.getUpgradePrice(access.Business, company, upgrade)
	if not price then
		return false, nil
	end
	return spend(player, access, price, "Upgrade", function()
		local levels: { [string]: number } = company.Upgrades or {}
		levels[upgrade] = BusinessRules.getLevel(company, upgrade) + 1
		company.Upgrades = levels
	end)
end

-- A closed business sells nothing and costs nothing.
function Module:SetOpen(
	player: Player,
	businessId: string,
	ownerId: number,
	isOpen: boolean
): (boolean, string?)
	local access = getAccess(player, businessId, ownerId)
	if not access then
		return false, nil
	end
	if access.Role == "Stocker" then
		return false, NOT_ALLOWED
	end
	access.Company.IsClosed = if isOpen then nil else true
	commit(access.Owner)
	return true, `{access.Business.Name} is {if isOpen then "open" else "closed"} now.`
end

function Module:Hire(player: Player, businessId: string, workerId: number): (boolean, string?)
	local business, company = getConfig().Businesses[businessId], getCompany(player, businessId)
	local worker = residents[workerId]
	if not business or not company or not worker or worker == player then
		return false, nil
	end
	local staff: { [string]: { Name: string, Role: Role } } = company.Staff or {}
	local count = 0
	for _ in staff do
		count += 1
	end
	if staff[tostring(workerId)] then
		return false, nil
	end
	if count >= BusinessRules.MaxStaff then
		return false, "You have no room for more workers."
	end
	staff[tostring(workerId)] = { Name = worker.Name, Role = "Stocker" }
	company.Staff = staff
	commit(player)
	getConfig().Notify(
		worker,
		`{player.DisplayName} hired you at {business.Name}. See Business on your phone.`
	)
	return true, nil
end

-- Works for someone who isn't in the game too.
function Module:SetRole(
	player: Player,
	businessId: string,
	workerId: number,
	role: Role
): (boolean, string?)
	local company = getCompany(player, businessId)
	local worker = company and company.Staff and company.Staff[tostring(workerId)]
	if not worker then
		return false, nil
	end
	worker.Role = role
	commit(player)
	return true, nil
end

-- Works for someone who isn't in the game too.
function Module:Fire(player: Player, businessId: string, workerId: number): (boolean, string?)
	local company = getCompany(player, businessId)
	local staff = company and company.Staff
	if not staff or not staff[tostring(workerId)] then
		return false, nil
	end
	staff[tostring(workerId)] = nil
	commit(player)
	local worker = residents[workerId]
	if worker then
		Module:Refresh(worker)
	end
	return true, nil
end

--[[
	Runs a minute of business at each of the player's open companies. Costs never take
	the till below zero.
]]
function Module:Trade(player: Player)
	local hasTraded = false
	for id, company in getOwned(player) do
		local business = getConfig().Businesses[id]
		if not business or company.IsClosed then
			continue
		end
		hasTraded = true
		-- Part of a sale is a chance of one, or a shop with one sale a minute could
		-- raise its prices for free.
		local sales = math.floor(BusinessRules.getSales(business, company) + random:NextNumber())
		local units = math.min(company.Stock, sales)
		local revenue = units * BusinessRules.getPrice(company, business.UnitPrice)
		local upkeep = math.min(BusinessRules.getUpkeep(business, company), company.Till + revenue)
		company.Stock -= units
		company.Till += revenue - upkeep
		addRecord(company, SALES_TEXT, revenue)
		addRecord(company, UPKEEP_TEXT, -upkeep)
		if units > 0 and company.Stock == 0 then
			getConfig().Notify(player, `📦 {business.Name} is out of stock.`)
		end
	end
	if hasTraded then
		Module:Refresh(player)
		Module:RefreshStaff(player)
	end
end

--[[
	Handles one request from a client. Nothing in it is trusted.
]]
function Module:HandleRequest(
	player: Player,
	action: unknown,
	businessId: unknown,
	ownerId: unknown,
	value: unknown
)
	if
		not limiter:Allow(player)
		or typeof(businessId) ~= "string"
		or typeof(ownerId) ~= "number"
	then
		return
	end
	local _, message = false, nil :: string?
	if action == "Buy" then
		_, message = Module:Buy(player, businessId)
	elseif action == "Sell" then
		_, message = Module:Sell(player, businessId)
	elseif action == "Collect" then
		_, message = Module:Collect(player, businessId)
	elseif action == "Open" or action == "Close" then
		_, message = Module:SetOpen(player, businessId, ownerId, action == "Open")
	elseif action == "Upgrade" and BusinessRules.isUpgrade(value) then
		_, message = Module:Upgrade(player, businessId, ownerId, value :: BusinessRules.Upgrade)
	elseif typeof(value) ~= "number" then
		return
	elseif action == "Order" then
		_, message = Module:Order(player, businessId, ownerId, value)
	elseif action == "Haul" then
		_, message = Module:SetHauler(player, businessId, ownerId, value)
	elseif action == "Price" then
		_, message = Module:SetPriceLevel(player, businessId, ownerId, value)
	elseif action == "Hire" then
		_, message = Module:Hire(player, businessId, value)
	elseif action == "Promote" or action == "Demote" then
		local role: Role = if action == "Promote" then "Manager" else "Stocker"
		_, message = Module:SetRole(player, businessId, value, role)
	elseif action == "Fire" then
		_, message = Module:Fire(player, businessId, value)
	end
	if message then
		getConfig().Notify(player, message)
	end
end

-- Forgets a player who left, and tells those who work for them.
function Module:Release(player: Player)
	residents[player.UserId] = nil
	visits[player] = nil
	for _, other in residents :: { [number]: Player } do
		Module:Refresh(other)
	end
end

function Module:Start()
	BusinessNetwork.Request.OnServerEvent:Connect(
		function(player, action, businessId, ownerId, value)
			Module:HandleRequest(player, action, businessId, ownerId, value)
		end
	)
	Players.PlayerRemoving:Connect(function(player)
		Module:Release(player)
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				Module:Receive(player)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(TRADE_SECONDS)
			for _, player in Players:GetPlayers() do
				Module:Trade(player)
			end
		end
	end)
end

return Module

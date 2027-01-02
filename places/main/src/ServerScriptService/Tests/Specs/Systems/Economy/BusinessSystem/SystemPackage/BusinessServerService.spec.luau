--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const NETWORK_PATH =
	game.ServerScriptService.Modules.Systems.Economy.BusinessSystem.SystemPackage.BusinessNetwork
jest.mock(NETWORK_PATH, function()
	local remote = { FireClient = function() end }
	return { Changed = remote, Opened = remote, Request = remote }
end)

const BusinessServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/BusinessSystem/SystemPackage/BusinessServerService"
) :: any

-- Holds 120 units, sells 2 a minute for $10 each, and costs $5 a minute to run.
const KIOSK = { Name = "Kiosk", Price = 1000, UnitCost = 4, UnitPrice = 10, Sales = 2, Upkeep = 5 }
const FAR = Vector3.new(500, 0, 0)

local saves = {} :: { [any]: any }
local nextUserId = 0

local function createPlayer(money: number): any
	local character = Instance.new("Model")
	Instance.new("Humanoid").Parent = character
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Parent = character
	nextUserId += 1
	local player = {
		Character = character,
		UserId = nextUserId,
		Name = `Player{nextUserId}`,
		DisplayName = `Player{nextUserId}`,
	}
	saves[player] = { Money = money, Owned = {} }
	BusinessServerService:Refresh(player)
	return player
end

local function createOwner(stock: number, till: number): (any, any)
	local player = createPlayer(0)
	local company =
		{ AcquiredAt = 1, Stock = stock, Till = till, Revenue = 0, Expenses = 0, Records = {} }
	saves[player].Owned.Kiosk = company
	BusinessServerService:OpenOffice(player, "Kiosk", Vector3.zero)
	return player, company
end

-- As if the truck had been on its way for long enough.
local function receive(owner: any, company: any)
	for _, delivery in company.Deliveries or {} do
		delivery.ArrivesAt = 0
	end
	BusinessServerService:Receive(owner)
end

local function hire(owner: any, role: string?): any
	local worker = createPlayer(5000)
	BusinessServerService:HandleRequest(owner, "Hire", "Kiosk", owner.UserId, worker.UserId)
	if role == "Manager" then
		BusinessServerService:HandleRequest(owner, "Promote", "Kiosk", owner.UserId, worker.UserId)
	end
	BusinessServerService:OpenOffice(worker, "Kiosk", Vector3.zero)
	return worker
end

describe("BusinessServerService", function()
	beforeEach(function()
		for player in saves do
			BusinessServerService:Release(player)
		end
		saves = {}
		BusinessServerService:Configure({
			Businesses = { Kiosk = KIOSK, Stall = KIOSK, Cart = KIOSK },
			MaxOwned = 2,
			SaleShare = 0.5,
			GetOwned = function(player)
				return saves[player] and saves[player].Owned
			end,
			Purchase = function(player, price, _, deliver): (boolean, string?)
				if saves[player].Money < price or not deliver() then
					return false, "No"
				end
				saves[player].Money -= price
				return true, nil
			end,
			Grant = function(player, amount)
				saves[player].Money += amount
				return true
			end,
			Notify = function() end,
			OnChanged = function() end,
		})
	end)

	it("sells a business once, at its stand, with some stock to start on", function()
		local player = createPlayer(5000)

		BusinessServerService:OpenOffice(player, "Kiosk", FAR)
		BusinessServerService:Buy(player, "Kiosk")
		local ownedFromAfar = saves[player].Owned.Kiosk
		BusinessServerService:OpenOffice(player, "Kiosk", Vector3.zero)
		BusinessServerService:Buy(player, "Kiosk")
		BusinessServerService:Buy(player, "Kiosk")

		expect(ownedFromAfar).toBeNil()
		expect(saves[player].Money).toBe(4000)
		expect(saves[player].Owned.Kiosk.Stock).toBe(30)
	end)

	it("lets a player own only so many", function()
		local player = createPlayer(5000)

		for _, id in { "Kiosk", "Stall", "Cart" } do
			BusinessServerService:OpenOffice(player, id, Vector3.zero)
			BusinessServerService:Buy(player, id)
		end

		expect(saves[player].Owned.Cart).toBeNil()
		expect(saves[player].Money).toBe(3000)
	end)

	it("sells stock and pays its costs each minute", function()
		local owner, company = createOwner(3, 0)

		BusinessServerService:Trade(owner)
		BusinessServerService:Trade(owner)

		expect(company.Stock).toBe(0)
		-- 3 sold for $30, and two minutes of costs.
		expect(company.Till).toBe(20)
		expect(company.Revenue).toBe(30)
		expect(company.Expenses).toBe(10)
		-- One for sales and one for costs, not one a minute.
		expect(#company.Records).toBe(2)
	end)

	it("never takes the till below zero", function()
		local owner, company = createOwner(0, 3)

		BusinessServerService:Trade(owner)

		expect(company.Till).toBe(0)
		expect(company.Expenses).toBe(3)
	end)

	it("neither sells nor costs anything while closed", function()
		local owner, company = createOwner(10, 50)

		BusinessServerService:HandleRequest(owner, "Close", "Kiosk", owner.UserId)
		BusinessServerService:Trade(owner)

		expect(company.Stock).toBe(10)
		expect(company.Till).toBe(50)
	end)

	it("orders what fits, from the till when it covers it and else from the owner", function()
		local owner, company = createOwner(110, 40)
		saves[owner].Money = 1000

		BusinessServerService:Order(owner, "Kiosk", owner.UserId, 1)
		local tillAfterFirst = company.Till
		receive(owner, company)
		company.Stock = 0
		BusinessServerService:Order(owner, "Kiosk", owner.UserId, 1)
		receive(owner, company)

		expect(tillAfterFirst).toBe(0)
		expect(company.Stock).toBe(120)
		expect(saves[owner].Money).toBe(520)
	end)

	it("pays out the till once", function()
		local owner, company = createOwner(0, 75)

		BusinessServerService:Collect(owner, "Kiosk")
		BusinessServerService:Collect(owner, "Kiosk")

		expect(company.Till).toBe(0)
		expect(saves[owner].Money).toBe(75)
	end)

	it("pays part of the price and the till for a business that is sold", function()
		local owner = createOwner(10, 75)

		BusinessServerService:Sell(owner, "Kiosk")
		BusinessServerService:Sell(owner, "Kiosk")

		expect(saves[owner].Owned.Kiosk).toBeNil()
		expect(saves[owner].Money).toBe(575)
	end)

	it("lets workers do what their role allows, with till money", function()
		local allowed = {}
		for _, role in { "None", "Stocker", "Manager" } do
			local owner, company = createOwner(0, 1000)
			local worker = if role == "None" then createPlayer(5000) else hire(owner, role)
			BusinessServerService:OpenOffice(worker, "Kiosk", Vector3.zero)
			local id = owner.UserId

			BusinessServerService:HandleRequest(worker, "Order", "Kiosk", id, 0.25)
			BusinessServerService:HandleRequest(worker, "Upgrade", "Kiosk", id, "Storage")
			BusinessServerService:HandleRequest(worker, "Price", "Kiosk", id, 2)
			BusinessServerService:HandleRequest(worker, "Close", "Kiosk", id)
			BusinessServerService:HandleRequest(worker, "Collect", "Kiosk", id)
			BusinessServerService:HandleRequest(worker, "Sell", "Kiosk", id)

			allowed[role] = {
				Ordered = company.Deliveries ~= nil,
				Upgraded = company.Upgrades ~= nil,
				Priced = company.PriceLevel ~= nil,
				Closed = company.IsClosed == true,
				TookMoney = saves[worker].Money ~= 5000,
				Lost = saves[owner].Owned.Kiosk == nil,
			}
		end

		local function expected(ordered: boolean, managed: boolean)
			return {
				Ordered = ordered,
				Upgraded = managed,
				Priced = managed,
				Closed = managed,
				TookMoney = false,
				Lost = false,
			}
		end
		expect(allowed).toEqual({
			None = expected(false, false),
			Stocker = expected(true, false),
			Manager = expected(true, true),
		})
	end)

	it("doesn't let a worker order more than the till covers", function()
		local owner, company = createOwner(0, 50)
		local worker = hire(owner)

		BusinessServerService:Order(worker, "Kiosk", owner.UserId, 1)

		expect(company.Deliveries).toBeNil()
		expect(company.Till).toBe(50)
		expect(saves[worker].Money).toBe(5000)
	end)

	it("stops a worker who was removed", function()
		local owner, company = createOwner(0, 1000)
		local worker = hire(owner, "Manager")

		BusinessServerService:HandleRequest(owner, "Fire", "Kiosk", owner.UserId, worker.UserId)
		BusinessServerService:Order(worker, "Kiosk", owner.UserId, 0.25)

		expect(company.Deliveries).toBeNil()
	end)

	it("keeps room for stock that is on its way", function()
		local owner, company = createOwner(0, 1000)

		BusinessServerService:Order(owner, "Kiosk", owner.UserId, 1)
		BusinessServerService:Receive(owner)
		BusinessServerService:Order(owner, "Kiosk", owner.UserId, 1)
		local stockBefore = company.Stock
		receive(owner, company)
		receive(owner, company)

		expect(stockBefore).toBe(0)
		expect(company.Stock).toBe(120)
		expect(company.Till).toBe(520)
	end)

	it("lets one person haul a delivery, once", function()
		local owner, company = createOwner(0, 1000)
		local worker, stranger = hire(owner), createPlayer(0)
		BusinessServerService:Order(owner, "Kiosk", owner.UserId, 1)

		BusinessServerService:SetHauler(stranger, "Kiosk", owner.UserId, 120)
		BusinessServerService:SetHauler(worker, "Kiosk", owner.UserId, 120)
		BusinessServerService:SetHauler(owner, "Kiosk", owner.UserId, 120)
		local haul = BusinessServerService:GetHaul(worker)
		local results = {}
		for _, player in { stranger, owner, worker, worker } do
			table.insert(results, BusinessServerService:FinishHaul(player))
		end

		-- A fifth of the $480 it cost.
		expect(haul.Pay).toBe(96)
		expect(results).toEqual({ false, false, true, false })
		expect(company.Stock).toBe(120)
		expect(#company.Deliveries).toBe(0)
	end)

	it("sells a shopper the cheapest open company's goods", function()
		local dear, dearCompany = createOwner(50, 0)
		local cheap, cheapCompany = createOwner(5, 0)
		BusinessServerService:SetPriceLevel(dear, "Kiosk", dear.UserId, 1)

		local first = BusinessServerService:GetOffer("Kiosk")
		local wasSold = BusinessServerService:SellGoods("Kiosk", first.OwnerId, 5, 60)
		local wasOversold = BusinessServerService:SellGoods("Kiosk", first.OwnerId, 1, 12)
		local second = BusinessServerService:GetOffer("Kiosk")
		dearCompany.IsClosed = true

		expect(first.OwnerId).toBe(cheap.UserId)
		expect({ wasSold, wasOversold }).toEqual({ true, false })
		expect(cheapCompany.Stock).toBe(0)
		expect(cheapCompany.Till).toBe(60)
		expect(second.OwnerId).toBe(dear.UserId)
		expect(BusinessServerService:GetOffer("Kiosk")).toBeNil()
		expect(BusinessServerService:SellGoods("Kiosk", dear.UserId, 1, 12)).toBe(false)
	end)

	it("charges more for each upgrade level and stops at the last", function()
		local owner, company = createOwner(0, 0)
		saves[owner].Money = 5000

		for _ = 1, 4 do
			BusinessServerService:Upgrade(owner, "Kiosk", owner.UserId, "Savings")
		end

		expect(company.Upgrades.Savings).toBe(3)
		-- 8%, 16%, and 30% of $1,000.
		expect(saves[owner].Money).toBe(4460)
	end)

	it("ignores requests that make no sense", function()
		local owner, company = createOwner(0, 1000)
		local id = owner.UserId

		BusinessServerService:HandleRequest(owner, "Order", "Kiosk", id, 0 / 0)
		BusinessServerService:HandleRequest(owner, "Order", "Kiosk", id, 50)
		BusinessServerService:HandleRequest(owner, "Order", "Kiosk", id, -1)
		BusinessServerService:HandleRequest(owner, "Upgrade", "Kiosk", id, "Everything")
		BusinessServerService:HandleRequest(owner, "Order", "Nowhere", id, 1)
		BusinessServerService:HandleRequest(owner, "Order", "Kiosk", "me", 1)
		BusinessServerService:HandleRequest(owner, "Price", "Kiosk", id, 0 / 0)
		BusinessServerService:HandleRequest(owner, "Price", "Kiosk", id, 40)

		expect(company.Deliveries).toBeNil()
		expect(company.PriceLevel).toBeNil()
		expect(company.Till).toBe(1000)
		expect(company.Upgrades).toBeNil()
	end)
end)

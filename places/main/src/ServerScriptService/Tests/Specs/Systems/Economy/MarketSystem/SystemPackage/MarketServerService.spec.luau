--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const afterEach = JestGlobals.afterEach
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

local view: any

const PACKAGE = game.ServerScriptService.Modules.Systems.Economy.MarketSystem.SystemPackage
jest.mock(PACKAGE.MarketNetwork, function()
	local remote = {
		FireClient = function(_, _, newView)
			view = newView
		end,
	}
	return { Opened = remote, Changed = remote, Request = remote }
end)

const MarketServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/MarketSystem/SystemPackage/MarketServerService"
) :: any

local player: any
local root: Part
local state: any
local cash, items = 0, {} :: { [string]: number }
local roll, bagLimit = 1, math.huge
local finishPickup = nil :: (() -> boolean)?
local offenses = {} :: { string }

MarketServerService:ObserveOffense(function(_, offense)
	table.insert(offenses, offense)
end)

local function addItem(_, id: string, amount: number): (boolean, string?)
	if (items[id] or 0) + amount > bagLimit then
		return false, "Full"
	end
	items[id] = (items[id] or 0) + amount
	return true, nil
end

local function getRow(id: string): any
	for _, rows in { view.Selling, view.Buying } do
		for _, row in rows do
			if row.Id == id then
				return row
			end
		end
	end
	error(`No row for {id}`)
end

-- Each request waits out the limit on how fast they can come.
local function request(action: unknown, id: unknown, amount: unknown, price: unknown)
	jest.advanceTimersByTime(1500)
	MarketServerService:HandleRequest(player, action, id, amount, price)
end

local function open(contactId: string)
	MarketServerService:Open(player, contactId, Vector3.zero)
end

describe("MarketServerService", function()
	beforeEach(function()
		jest.useFakeTimers()
		-- The start of a period, so prices don't change during a test.
		jest.setSystemTime(600 * 1000 * 1000)
		local character = Instance.new("Model")
		Instance.new("Humanoid").Parent = character
		root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Parent = character
		player = { Character = character }
		state = { HeatUntil = 0, NextPickupAt = 0, Period = 0, Deals = {} }
		cash, items, roll, bagLimit = 1000, {}, 0.99, math.huge
		finishPickup = nil
		offenses = {}
		MarketServerService:Configure({
			Goods = {
				Paint = { Price = 100, Limit = 5 },
				Jar = { Price = 200, Limit = 5 },
			},
			Contacts = {
				First = { Name = "First", Sells = { "Paint" } },
				Second = { Name = "Second", Sells = { "Jar" } },
			},
			Stashes = { { Paint = 2, Jar = 1 } },
			GetState = function()
				return state
			end,
			Purchase = function(_, price, _, deliver): (boolean, string?)
				if price > cash or not deliver() then
					return false, "No"
				end
				cash -= price
				return true, nil
			end,
			Grant = function(_, amount)
				cash += amount
				return true
			end,
			AddItem = addItem,
			RemoveItem = function(_, id, amount): (boolean, string?)
				if (items[id] or 0) < amount then
					return false, "No"
				end
				items[id] -= amount
				return true, nil
			end,
			StartPickup = function(_, _, onFinished)
				finishPickup = onFinished
				return nil
			end,
			Notify = function() end,
			OnChanged = function() end,
			Roll = function()
				return roll
			end,
		})
	end)

	afterEach(function()
		player.Character:Destroy()
		jest.useRealTimers()
	end)

	it("moves goods and money exactly, and earns only by carrying them elsewhere", function()
		open("First")
		local cost = getRow("Paint").Price
		request("Buy", "Paint", 2, cost)
		local cashAfterBuying = cash
		request("Sell", "Paint", 2, cost)
		local cashAtSeller = cash
		open("Second")
		local worth = getRow("Paint").Price
		request("Sell", "Paint", 2, worth)

		expect(cashAfterBuying).toBe(1000 - cost * 2)
		expect(cashAtSeller).toBe(cashAfterBuying)
		expect(cash).toBe(cashAfterBuying + worth * 2)
		expect(worth > cost).toBe(true)
		expect(items.Paint).toBe(0)
		expect(offenses).toEqual({ "Sale" })
	end)

	it("deals in only so many until prices change", function()
		items.Jar = 20
		open("First")
		request("Sell", "Jar", 5, getRow("Jar").Price)
		request("Sell", "Jar", 1, getRow("Jar").Price)
		local soldBefore = 20 - items.Jar

		jest.advanceTimersByTime(600 * 1000)
		open("First")
		request("Sell", "Jar", 1, getRow("Jar").Price)

		expect(soldBefore).toBe(5)
		expect(items.Jar).toBe(14)
	end)

	it("refuses a price the player didn't see, and dealing from far away", function()
		items.Jar = 5
		open("First")
		request("Sell", "Jar", 1, getRow("Jar").Price + 1)
		root.Position = Vector3.new(50, 0, 0)
		request("Sell", "Jar", 1, getRow("Jar").Price)

		expect(items.Jar).toBe(5)
		expect(cash).toBe(1000)
	end)

	it("refuses amounts and items that could make money", function()
		items.Jar = 5
		open("First")
		local price = getRow("Jar").Price
		for _, amount in { 0, -1, 0.5, 0 / 0, math.huge, "1", 6 } :: { any } do
			request("Sell", "Jar", amount, price)
			request("Buy", "Paint", amount, getRow("Paint").Price)
		end
		request("Sell", {}, 1, price)
		request("Sell", "Crown", 1, price)

		expect(items).toEqual({ Jar = 5 })
		expect(cash).toBe(1000)
	end)

	it("springs a trap only on someone with heat, and takes just those goods", function()
		items.Jar = 5
		roll = 0
		open("First")
		request("Sell", "Jar", 1, getRow("Jar").Price)
		local cashAfterSale = cash
		state.HeatUntil = os.time() + 600
		request("Sell", "Jar", 1, getRow("Jar").Price)

		expect(cashAfterSale > 1000).toBe(true)
		expect(cash).toBe(cashAfterSale)
		expect(items.Jar).toBe(3)
		expect(MarketServerService:GetHeat(player) < 60).toBe(true)
		expect(offenses).toEqual({ "Sale", "Trap" })
	end)

	it("hands over a stash at the end of a pickup, and makes the next one wait", function()
		open("First")
		request("Pickup")
		local first = finishPickup :: () -> boolean
		finishPickup = nil
		first()
		request("Pickup")
		local isBlocked = finishPickup == nil
		jest.advanceTimersByTime(600 * 1000)
		request("Pickup")

		expect(items).toEqual({ Paint = 2, Jar = 1 })
		expect(isBlocked).toBe(true)
		expect(finishPickup == nil).toBe(false)
	end)

	it("pays half for the part of a stash that doesn't fit", function()
		bagLimit = 1
		open("First")
		request("Pickup");
		(finishPickup :: () -> boolean)()

		expect(items).toEqual({ Jar = 1 })
		expect(cash).toBe(1100)
	end)
end)

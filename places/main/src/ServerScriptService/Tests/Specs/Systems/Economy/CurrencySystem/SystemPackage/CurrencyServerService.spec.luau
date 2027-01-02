--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const NETWORK_PATH =
	game.ServerScriptService.Modules.Systems.Economy.CurrencySystem.SystemPackage.CurrencyNetwork
jest.mock(NETWORK_PATH, function()
	local remote = { FireClient = function() end }
	return { Changed = remote, AtmOpened = remote, Request = remote }
end)

const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
) :: any

local accounts = {} :: { [any]: any }

local function createPlayer(cash: number, bank: number): any
	local character = Instance.new("Model")
	Instance.new("Humanoid").Parent = character
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = Vector3.zero
	root.Parent = character
	local player = { Character = character, DisplayName = "Tester" }
	accounts[player] = { Cash = cash, Bank = bank, History = {} }
	return player
end

local function getBalances(player: any): { number }
	return { accounts[player].Cash, accounts[player].Bank }
end

local function deliver(): (boolean, string?)
	return true, nil
end

describe("CurrencyServerService", function()
	beforeEach(function()
		accounts = {}
		CurrencyServerService:Configure({
			GetAccount = function(player)
				return accounts[player]
			end,
			Notify = function() end,
			OnTransferred = function() end,
		})
	end)

	it("moves money between cash and bank only at an ATM", function()
		local player = createPlayer(100, 50)

		expect((CurrencyServerService:Deposit(player, 30))).toBe(false)

		CurrencyServerService:OpenAtm(player, Vector3.zero)
		expect(CurrencyServerService:Deposit(player, 30)).toBe(true)
		expect(getBalances(player)).toEqual({ 70, 80 })
		expect(CurrencyServerService:Withdraw(player, 80)).toBe(true)
		expect(getBalances(player)).toEqual({ 150, 0 })

		CurrencyServerService:OpenAtm(player, Vector3.new(100, 0, 0))
		expect((CurrencyServerService:Deposit(player, 1))).toBe(false)
	end)

	it("refuses amounts that could make or break a balance", function()
		local player, other = createPlayer(100, 100), createPlayer(0, 0)
		CurrencyServerService:OpenAtm(player, Vector3.zero)
		local accepted = {}

		for _, amount in { 0, -5, 0.5, 0 / 0, math.huge, 101 } do
			for _, name in { "Deposit", "Withdraw" } do
				if CurrencyServerService[name](CurrencyServerService, player, amount) then
					table.insert(accepted, name .. tostring(amount))
				end
			end
			if CurrencyServerService:Transfer(player, other, amount) then
				table.insert(accepted, "Transfer" .. tostring(amount))
			end
		end

		expect(accepted).toEqual({})
		expect(getBalances(player)).toEqual({ 100, 100 })
		expect(getBalances(other)).toEqual({ 0, 0 })
	end)

	it("sends bank money to another player without changing the total", function()
		local sender, receiver = createPlayer(0, 100), createPlayer(0, 5)
		CurrencyServerService:OpenAtm(sender, Vector3.zero)

		expect(CurrencyServerService:Transfer(sender, receiver, 60)).toBe(true)
		expect((CurrencyServerService:Transfer(sender, sender, 10))).toBe(false)
		expect(getBalances(sender)).toEqual({ 0, 40 })
		expect(getBalances(receiver)).toEqual({ 0, 65 })
	end)

	it("pays with cash first, and from the bank when cash runs short", function()
		local player = createPlayer(50, 200)

		expect(CurrencyServerService:Purchase(player, 40, "A", deliver)).toBe(true)
		expect(CurrencyServerService:Purchase(player, 40, "B", deliver)).toBe(true)
		expect(getBalances(player)).toEqual({ 10, 160 })
	end)

	it("charges nothing when a purchase fails", function()
		local player = createPlayer(50, 0)
		local deliveries = 0

		expect((CurrencyServerService:Purchase(player, 20, "Full bag", function()
			return false, "full"
		end))).toBe(false)
		expect((CurrencyServerService:Purchase(player, 51, "Too dear", function()
			deliveries += 1
			return true, nil
		end))).toBe(false)
		expect(deliveries).toBe(0)
		expect(getBalances(player)).toEqual({ 50, 0 })
		expect(accounts[player].History).toEqual({})
	end)

	it("keeps only the latest transactions", function()
		local player = createPlayer(0, 0)

		for index = 1, 30 do
			CurrencyServerService:Grant(player, index, "Pay")
		end

		local history = accounts[player].History
		expect(#history).toBe(25)
		expect(history[25].Amount).toBe(30)
	end)

	it("gives a client no way to add money", function()
		local player = createPlayer(10, 10)
		CurrencyServerService:OpenAtm(player, Vector3.zero)

		CurrencyServerService:HandleRequest(player, "Grant", 500)
		CurrencyServerService:HandleRequest(player, "Withdraw", -500)
		CurrencyServerService:HandleRequest(player, "Transfer", 5, "someone")
		CurrencyServerService:HandleRequest(player, {}, "5")

		expect(getBalances(player)).toEqual({ 10, 10 })
	end)

	it("swaps cash only together with the goods", function()
		local first, second = createPlayer(100, 0), createPlayer(10, 0)
		local function refuse(): (boolean, string?)
			return false, "No"
		end

		expect((CurrencyServerService:Exchange(first, 50, second, 0, refuse))).toBe(false)
		expect((CurrencyServerService:Exchange(first, 0, second, 11, deliver))).toBe(false)
		expect((CurrencyServerService:Exchange(first, -5, second, 0, deliver))).toBe(false)
		expect(getBalances(first)).toEqual({ 100, 0 })

		expect(CurrencyServerService:Exchange(first, 50, second, 10, deliver)).toBe(true)
		expect(getBalances(first)).toEqual({ 60, 0 })
		expect(getBalances(second)).toEqual({ 50, 0 })
	end)
end)

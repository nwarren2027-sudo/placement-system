--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const afterEach = JestGlobals.afterEach
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const PACKAGE =
	game:GetService("ServerScriptService").Modules.Systems.Social.GangSystem.SystemPackage

const PRICE, START_CASH = 100, 1000

type Save = { Cash: number, Fish: number, Gang: { Id: string, Transfer: any } }
local saves: { [any]: Save }
local stored: { [string]: any }
-- "Down" changes nothing, and "Silent" saves without an answer.
local storeState: "Up" | "Down" | "Silent"
local canSavePlayers: boolean
local isNear: boolean
local GangServerService: any

local function addPlayer(id: number): any
	local player = { UserId = id, DisplayName = `P{id}` }
	saves[player] = { Cash = START_CASH, Fish = 10, Gang = { Id = "", Transfer = nil } }
	GangServerService:LoadAsync(player)
	return player
end

local function act(player: any, ...: any)
	-- Past the request limit's window.
	jest.advanceTimersByTime(1100)
	GangServerService:HandleRequestAsync(player, ...)
end

local function getFunds(player: any): number
	return stored[`Gang/{saves[player].Gang.Id}`].Funds
end

local function getStash(player: any): { [string]: number }
	return stored[`Gang/{saves[player].Gang.Id}`].Stash or {}
end

describe("GangServerService", function()
	beforeEach(function()
		jest.useFakeTimers()
		jest.resetModules()
		saves, stored, storeState, canSavePlayers = {}, {}, "Up", true
		isNear = true
		jest.mock(PACKAGE.GangNetwork, function()
			return { Changed = { FireClient = function() end } }
		end)
		jest.mock(PACKAGE.GangStore, function()
			return {
				readAsync = function(key)
					return storeState == "Up", stored[key]
				end,
				updateAsync = function(key, change)
					if storeState ~= "Down" then
						local new: any = change(stored[key])
						stored[key] = if new == nil then stored[key] else new
					end
					return storeState == "Up"
				end,
				removeAsync = function(key)
					stored[key] = nil
				end,
				announceAsync = function() end,
			}
		end)
		GangServerService = require(PACKAGE.GangServerService) :: any
		GangServerService:Configure({
			Price = PRICE,
			GetRecord = function(player)
				return saves[player].Gang
			end,
			Charge = function(player, amount): (boolean, string?)
				if saves[player].Cash < amount then
					return false, "Too poor"
				end
				saves[player].Cash -= amount
				return true, nil
			end,
			Grant = function(player, amount)
				saves[player].Cash += amount
				return true
			end,
			TakeItems = function(player, items)
				saves[player].Fish -= items.Fish or 0
				return true
			end,
			GiveItems = function(player, items)
				saves[player].Fish += items.Fish
				return true
			end,
			IsStorable = function(itemId)
				return itemId == "Fish"
			end,
			GetHeadquartersPrice = function(id)
				return if id == "Hall" then PRICE else nil
			end,
			GetUpgradePrice = function()
				return nil
			end,
			SaleShare = 0.7,
			IsAtHeadquarters = function()
				return isNear
			end,
			IsAtStash = function()
				return isNear
			end,
			IsLook = function(emblem, color)
				return emblem == "x" and color == "Teal"
			end,
			IsNameFineAsync = function(_, name)
				return name ~= "Bad Word"
			end,
			Notify = function() end,
			OnChanged = function() end,
			Save = function() end,
			SaveAsync = function()
				return canSavePlayers
			end,
		})
	end)
	afterEach(function()
		jest.useRealTimers()
	end)

	it("starts a gang with a name nobody has, and charges only then", function()
		local first, second = addPlayer(1), addPlayer(2)

		act(first, "Create", " Bay  Kings ", "x", "Teal")
		act(second, "Create", "baykings", "x", "Teal")
		act(second, "Create", "Bad Word", "x", "Teal")
		act(second, "Create", "<b>", "x", "Teal")
		act(second, "Create", "Fine Name", "y", "Teal")

		expect(GangServerService:GetGang(first).Name).toBe("Bay Kings")
		expect(saves[first].Cash).toBe(START_CASH - PRICE)
		expect(GangServerService:GetGang(second)).toBeNil()
		expect(saves[second].Cash).toBe(START_CASH)
	end)

	it("lets in only people who were invited", function()
		local leader, guest = addPlayer(1), addPlayer(2)
		act(leader, "Create", "Bay Kings", "x", "Teal")
		local gangId = saves[leader].Gang.Id

		act(guest, "Join", gangId)

		expect(saves[guest].Gang.Id).toBe("")
	end)

	it("tells everyone on the server when someone is removed elsewhere", function()
		local leader = addPlayer(1)
		act(leader, "Create", "Bay Kings", "x", "Teal")
		local key = `Gang/{saves[leader].Gang.Id}`
		local new: any = table.clone(stored[key])
		new.Members, new.Version = {}, new.Version + 1
		stored[key] = new

		GangServerService:LoadAsync(leader)

		expect(saves[leader].Gang.Id).toBe("")
	end)

	it("frees the name once the last one leaves", function()
		local leader, other = addPlayer(1), addPlayer(2)
		act(leader, "Create", "Bay Kings", "x", "Teal")
		act(leader, "Leave")

		act(other, "Create", "Bay Kings", "x", "Teal")

		expect(GangServerService:GetGang(leader)).toBeNil()
		expect(GangServerService:GetGang(other).Name).toBe("Bay Kings")
	end)

	it("refuses amounts that aren't whole dollars", function()
		local leader = addPlayer(1)
		act(leader, "Create", "Bay Kings", "x", "Teal")
		for _, amount in { 0, -5, 1.5, 0 / 0, math.huge, "10" } :: { any } do
			act(leader, "Deposit", amount)
		end

		expect(getFunds(leader)).toBe(0)
	end)

	it.each({
		{ name = "the gang save is down", state = "Down", canSave = true },
		{ name = "the gang save doesn't answer", state = "Silent", canSave = true },
		{ name = "the player's save is down", state = "Up", canSave = false },
	})("neither makes nor loses money or items when $name", function(case: any)
		local leader = addPlayer(1)
		act(leader, "Create", "Bay Kings", "x", "Teal")
		act(leader, "Deposit", 400)
		act(leader, "BuyHeadquarters", "Hall")
		act(leader, "MoveItems", { Fish = 4 })
		local total = saves[leader].Cash + getFunds(leader)

		for _, change in
			{
				{ "Deposit", 200 },
				{ "Withdraw", 200 },
				{ "MoveItems", { Fish = 3 } },
				{ "MoveItems", { Fish = -3 } },
			} :: { { any } }
		do
			storeState, canSavePlayers = case.state, case.canSave
			act(leader, table.unpack(change))
			storeState, canSavePlayers = "Up", true
			GangServerService:LoadAsync(leader)
		end

		expect(saves[leader].Gang.Transfer).toBeNil()
		expect(saves[leader].Cash + getFunds(leader)).toBe(total)
		expect(getFunds(leader)).toBe(300)
		expect(saves[leader].Fish).toBe(6)
		expect(getStash(leader)).toEqual({ Fish = 4 })
	end)

	it("moves items only at the stash, and only real amounts of what it takes", function()
		local leader = addPlayer(1)
		act(leader, "Create", "Bay Kings", "x", "Teal")
		act(leader, "Deposit", PRICE)
		isNear = false
		act(leader, "BuyHeadquarters", "Hall")
		expect(GangServerService:GetGang(leader).Headquarters).toBeNil()
		isNear = true
		act(leader, "BuyHeadquarters", "Hall")
		for _, items in
			{ { Fish = 0.5 }, { Fish = 0 / 0 }, { Fish = math.huge }, { Loot = 1 }, { 1 }, "Fish" } :: { any }
		do
			act(leader, "MoveItems", items)
		end
		isNear = false
		act(leader, "MoveItems", { Fish = 1 })

		expect(GangServerService:GetGang(leader).Headquarters).toBe("Hall")
		expect(getStash(leader)).toEqual({})
		expect(saves[leader].Fish).toBe(10)
	end)
end)

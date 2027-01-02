--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const afterEach = JestGlobals.afterEach
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const PACKAGE =
	game:GetService("ServerScriptService").Modules.Systems.Social.RaidSystem.SystemPackage
const CRATE = 1000

local players: { any }
local funds: { [string]: number }
local raider, guard, visitor
local RaidServerService: any

local function addPlayer(userId: number, gangId: string): any
	local player = { UserId = userId, GangId = gangId, IsAtFlag = false, IsAbsent = false }
	table.insert(players, player)
	return player
end

local function getGang(player: any): any
	return {
		Id = player.GangId,
		Name = player.GangId,
		Headquarters = "Hall",
		Funds = funds[player.GangId],
		Members = { [tostring(player.UserId)] = { Name = "P", Rank = player.Rank or "Leader" } },
	}
end

local function wait(seconds: number)
	jest.advanceTimersByTime(seconds * 1000)
	RaidServerService:Step()
end

local function getState(index: number): string
	return RaidServerService:GetRaid().Crates[index].State
end

-- Skips the warning.
local function startRaid()
	RaidServerService:StartAsync(raider, "Blue")
	wait(120)
end

local function steal(index: number)
	raider.IsAtFlag = false
	RaidServerService:UseCrate(raider, index)
	raider.IsAtFlag = true
	RaidServerService:Step()
end

describe("RaidServerService", function()
	beforeEach(function()
		jest.useFakeTimers()
		jest.resetModules()
		jest.mock(PACKAGE.RaidNetwork, function()
			return {}
		end)
		players, funds = {}, { Red = 20000, Blue = 50000, Green = 20000 }
		raider, guard, visitor = addPlayer(1, "Red"), addPlayer(2, "Blue"), addPlayer(3, "Green")
		RaidServerService = require(PACKAGE.RaidServerService) :: any
		RaidServerService:Configure({
			GetPlayers = function()
				return players
			end,
			GetGang = getGang,
			GetHeadquartersName = function(id)
				return id
			end,
			BeginAsync = function()
				return nil
			end,
			TakeAsync = function(fromId, toId, amount)
				funds[fromId] -= amount
				funds[toId] += amount
				return amount
			end,
			GetAbsence = function(player)
				return if player.IsAbsent then "Away" else nil
			end,
			GetBurden = function()
				return nil
			end,
			IsAtFlag = function(player)
				return player.IsAtFlag
			end,
			IsInReach = function()
				return true
			end,
			Notify = function() end,
			OnCrateChanged = function() end,
			OnChanged = function() end,
		})
	end)
	afterEach(function()
		jest.useRealTimers()
	end)

	it("moves the money of every crate that reached the flag, once time is up", function()
		startRaid()
		steal(1)
		steal(2)
		local result = {}
		RaidServerService:ObserveFinished(function(_, taken, kept)
			result = { taken, kept }
		end)
		-- Still on its way when the time is up.
		raider.IsAtFlag = false
		RaidServerService:UseCrate(raider, 3)

		wait(300)

		expect(RaidServerService:GetRaid()).toBeNil()
		expect(result).toEqual({ 2, 3 })
		expect(funds).toEqual({ Red = 20000 + 2 * CRATE, Blue = 50000 - 2 * CRATE, Green = 20000 })
	end)

	it("ends early, with the most that can be lost, when every crate is taken", function()
		startRaid()
		for index = 1, 5 do
			steal(index)
		end

		expect(RaidServerService:GetRaid()).toBeNil()
		expect(funds.Blue).toBe(50000 - 5 * CRATE)
	end)

	it("touches no crate before the warning is over", function()
		RaidServerService:StartAsync(raider, "Blue")
		wait(119)

		RaidServerService:UseCrate(raider, 1)

		expect(getState(1)).toBe("Home")
	end)

	it("lets only the two gangs touch crates, and only raiders carry them", function()
		startRaid()

		RaidServerService:UseCrate(visitor, 1)
		RaidServerService:UseCrate(guard, 1)

		expect(getState(1)).toBe("Home")
	end)

	it("makes a carrier who is hit drop the crate, which a defender can bring back", function()
		startRaid()
		RaidServerService:UseCrate(raider, 1)

		RaidServerService:OnHit(raider)
		RaidServerService:UseCrate(raider, 1)
		local afterHit = getState(1)
		RaidServerService:UseCrate(guard, 1)

		expect(afterHit).toBe("Dropped")
		expect(getState(1)).toBe("Home")
	end)

	it("drops what someone carries who is knocked out, and returns it if nobody comes", function()
		startRaid()
		RaidServerService:UseCrate(raider, 1)
		raider.IsAbsent = true

		RaidServerService:Step()
		local afterKnockout = getState(1)
		wait(31)

		expect(afterKnockout).toBe("Dropped")
		expect(getState(1)).toBe("Home")
	end)

	it("ends once no defender is left, and takes no more than was carried off", function()
		startRaid()
		steal(1)
		table.remove(players, table.find(players, guard))

		RaidServerService:Step()

		expect(RaidServerService:GetRaid()).toBeNil()
		expect(funds.Blue).toBe(50000 - CRATE)
	end)

	it("refuses a second raid, and raiders of a low rank", function()
		raider.Rank = "Member"
		RaidServerService:StartAsync(raider, "Blue")
		local afterMember = RaidServerService:GetRaid()
		raider.Rank = "Captain"
		RaidServerService:StartAsync(raider, "Blue")

		RaidServerService:StartAsync(visitor, "Red")

		expect(afterMember).toBeNil()
		expect(RaidServerService:GetRaid().Attacker.Id).toBe("Red")
	end)
end)

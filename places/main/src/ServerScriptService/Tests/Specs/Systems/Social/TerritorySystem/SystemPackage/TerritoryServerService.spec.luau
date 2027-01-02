--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const PACKAGE =
	game:GetService("ServerScriptService").Modules.Systems.Social.TerritorySystem.SystemPackage
const PAY = 1000

local stored: any
local isStoreUp: boolean
local people: { any }
local funds: { [string]: number }
local told: { [string]: number }
local TerritoryServerService: any

local function createPlayer(gangId: string?): any
	return {
		Gang = gangId and { Id = gangId, Name = gangId, Emblem = "🦈", Color = "Red" },
	}
end

-- As another server would save it.
local function saveHolder(gangId: string, age: number)
	stored = {
		Version = if stored then stored.Version + 1 else 1,
		Holders = {
			A = {
				GangId = gangId,
				Name = gangId,
				Emblem = "🦈",
				Color = "Red",
				LockedUntil = os.time() - age + 600,
				PaidAt = os.time() - age,
			},
		},
	}
end

describe("TerritoryServerService", function()
	beforeEach(function()
		jest.resetModules()
		stored, isStoreUp, people, funds, told = nil, true, {}, {}, {}
		TerritoryServerService = require(PACKAGE.TerritoryServerService) :: any
		TerritoryServerService:Configure({
			Ids = { "A" },
			GetPay = function()
				return PAY
			end,
			GetPeople = function()
				return people
			end,
			GetGang = function(player: any)
				return player.Gang
			end,
			GetGangIds = function()
				return { "Red", "Blue" }
			end,
			IsReady = function()
				return true
			end,
			ReadAsync = function()
				return isStoreUp, stored
			end,
			UpdateAsync = function(change)
				if isStoreUp then
					stored = change(stored) or stored
				end
				return isStoreUp
			end,
			AddFundsAsync = function(gangId, amount)
				funds[gangId] = (funds[gangId] or 0) + amount
				return true
			end,
			NotifyGang = function(gangId)
				told[gangId] = (told[gangId] or 0) + 1
			end,
			GetName = function(id)
				return id
			end,
			OnChanged = function() end,
		})
	end)

	it("saves a finished capture", function()
		people = { createPlayer("Red") }

		TerritoryServerService:Step(100)

		expect(stored.Holders.A.GangId).toBe("Red")
	end)

	it("counts nobody who has no gang", function()
		local visitor = createPlayer(nil)
		people = { visitor }

		TerritoryServerService:Step(100)

		expect(stored).toBeNil()
		expect(TerritoryServerService:GetContested(visitor)).toBeNil()
	end)

	it("leaves a place alone that another server gave away first", function()
		people = { createPlayer("Red") }
		saveHolder("Blue", 0)

		TerritoryServerService:Step(100)

		expect(stored.Holders.A.GangId).toBe("Blue")
		expect(TerritoryServerService:GetObstacle("A", "Red")).toBe("Locked")
	end)

	it("lets a gang try again after the save service was down", function()
		people = { createPlayer("Red") }
		isStoreUp = false
		TerritoryServerService:Step(100)
		isStoreUp = true

		TerritoryServerService:Step(100)

		expect(stored.Holders.A.GangId).toBe("Red")
	end)

	it("warns the holder of an attack", function()
		saveHolder("Blue", 700)
		TerritoryServerService:RefreshAsync()
		people = { createPlayer("Red") }

		TerritoryServerService:Step(1)

		expect(told.Blue).toBe(1)
	end)

	it("pays what is due once", function()
		saveHolder("Blue", 700)
		TerritoryServerService:RefreshAsync()

		TerritoryServerService:PayAsync()
		TerritoryServerService:PayAsync()

		expect(funds).toEqual({ Blue = PAY })
	end)

	it("pays nothing when the payment can't be marked", function()
		saveHolder("Blue", 700)
		TerritoryServerService:RefreshAsync()
		isStoreUp = false

		TerritoryServerService:PayAsync()

		expect(funds).toEqual({})
	end)
end)

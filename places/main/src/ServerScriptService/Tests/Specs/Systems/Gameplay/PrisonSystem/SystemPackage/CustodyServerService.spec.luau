--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const afterEach = JestGlobals.afterEach
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const CustodyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PrisonSystem/SystemPackage/CustodyServerService"
) :: any

local player: any
local record: any
local releases = 0

local function pass(seconds: number)
	jest.advanceTimersByTime(seconds * 1000)
end

describe("CustodyServerService", function()
	beforeEach(function()
		jest.useFakeTimers()
		player, record, releases = {}, { SentenceEndsAt = 0 }, 0
		CustodyServerService:Configure({
			GetRecord = function()
				return record
			end,
			OnArrested = function() end,
			OnChanged = function() end,
			OnReleased = function()
				releases += 1
			end,
		})
	end)
	afterEach(function()
		jest.useRealTimers()
	end)

	it("lets a player out once, and only after their time", function()
		CustodyServerService:Arrest(player, 90)
		pass(80)
		local wasEarly = CustodyServerService:Release(player)
		pass(10)
		local wasOnTime = CustodyServerService:Release(player)
		local wasTwice = CustodyServerService:Release(player)

		expect({ wasEarly, wasOnTime, wasTwice }).toEqual({ false, true, false })
		expect(releases).toBe(1)
	end)

	it("doesn't hold someone longer for being arrested again", function()
		CustodyServerService:Arrest(player, 90)
		CustodyServerService:Arrest(player, 300)
		pass(90)

		expect(CustodyServerService:Release(player)).toBe(true)
	end)

	it("takes off no more time than there is left", function()
		CustodyServerService:Arrest(player, 50)

		expect(CustodyServerService:Reduce(player, 30)).toBe(30)
		expect(CustodyServerService:Reduce(player, 30)).toBe(20)
		expect(CustodyServerService:Release(player)).toBe(true)
		expect(CustodyServerService:Reduce(player, 30)).toBe(0)
	end)

	it("lets out a player who never asks", function()
		CustodyServerService:Arrest(player, 90)
		pass(100)
		CustodyServerService:Update(player)
		local wasHeld = CustodyServerService:IsHeld(player)
		pass(20)
		CustodyServerService:Update(player)

		expect(wasHeld).toBe(true)
		expect(CustodyServerService:IsHeld(player)).toBe(false)
		expect(releases).toBe(1)
	end)
end)

--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const afterEach = JestGlobals.afterEach
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const WantedServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PoliceSystem/SystemPackage/WantedServerService"
) :: any

const HERE, THERE = Vector3.zero, Vector3.new(40, 0, 0)
-- In milliseconds.
const HIDE, HOLD = 25000, 3000

local player: any
local catches = {} :: { number }

local function watch(milliseconds: number, seenPosition: Vector3?, isHeld: boolean)
	for _ = 1, milliseconds / 500 do
		jest.advanceTimersByTime(500)
		WantedServerService:Watch(player, seenPosition, isHeld)
	end
end

describe("WantedServerService", function()
	beforeEach(function()
		jest.useFakeTimers()
		player, catches = {}, {}
		WantedServerService:Configure({
			Notify = function() end,
			OnCaught = function(_, level)
				table.insert(catches, level)
			end,
			OnChanged = function() end,
		})
	end)
	afterEach(function()
		WantedServerService:Clear(player)
		jest.useRealTimers()
	end)

	it("raises the alert with each offense, up to three", function()
		local levels = {}
		for _, level in { 1, 1, 3, 1 } do
			WantedServerService:Report(player, level, "", HERE)
			table.insert(levels, WantedServerService:GetLevel(player))
		end

		expect(levels).toEqual({ 1, 2, 3, 3 })
	end)

	it("lowers the alert one level for each stretch nobody sees the player", function()
		WantedServerService:Report(player, 2, "", HERE)

		watch(HIDE, nil, false)
		local afterOne = WantedServerService:GetLevel(player)
		watch(HIDE, nil, false)

		expect(afterOne).toBe(1)
		expect(WantedServerService:GetLevel(player)).toBe(0)
		expect(catches).toEqual({})
	end)

	it("starts the wait over, and the search from there, when someone sees the player", function()
		WantedServerService:Report(player, 1, "", HERE)

		watch(HIDE - 2000, nil, false)
		watch(500, THERE, false)
		watch(HIDE - 2000, nil, false)

		expect(WantedServerService:GetLevel(player)).toBe(1)
		expect(WantedServerService:GetLastSeen(player)).toBe(THERE)
	end)

	it("doesn't count hiding while the police are still on their way", function()
		WantedServerService:Report(player, 1, "", HERE)

		for _ = 1, 2 * HIDE / 500 do
			jest.advanceTimersByTime(500)
			WantedServerService:Watch(player, nil, false, true)
		end
		local whileComing = WantedServerService:GetLevel(player)
		watch(HIDE, nil, false)

		expect(whileComing).toBe(1)
		expect(WantedServerService:GetLevel(player)).toBe(0)
	end)

	it("catches a player once, after holding them without a break", function()
		WantedServerService:Report(player, 2, "", HERE)

		watch(HOLD - 500, HERE, true)
		watch(500, HERE, false)
		watch(HOLD - 500, HERE, true)
		local early = #catches
		watch(HOLD, HERE, true)

		expect(early).toBe(0)
		expect(catches).toEqual({ 2 })
		expect(WantedServerService:GetLevel(player)).toBe(0)
	end)
end)

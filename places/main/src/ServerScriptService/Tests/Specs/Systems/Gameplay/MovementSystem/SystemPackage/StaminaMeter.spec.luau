--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const StaminaMeter = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/MovementSystem/SystemPackage/StaminaMeter"
)

describe("StaminaMeter", function()
	local meter: StaminaMeter.StaminaMeter

	beforeEach(function()
		meter = StaminaMeter.new({
			Max = 100,
			DrainPerSecond = 10,
			RefillPerSecond = 20,
			RefillDelay = 2,
			RecoverAt = 60,
		})
	end)

	it("drains while sprinting and stops the sprint when empty", function()
		expect(meter:Step(5, true)).toBe(true)
		expect(meter:GetFraction()).toBe(0.5)

		expect(meter:Step(6, true)).toBe(false)
		expect(meter:GetFraction()).toBe(0)
	end)

	it("starts to refill only after a rest, and never past full", function()
		meter:Step(5, true)

		meter:Step(1, false)
		expect(meter:GetFraction()).toBe(0.5)

		meter:Step(1, false)
		expect(meter:GetFraction()).toBe(0.7)

		meter:Step(60, false)
		expect(meter:GetFraction()).toBe(1)
	end)

	it("keeps a tired player from sprinting until enough comes back", function()
		meter:Step(10, true)

		meter:Step(2, false)
		expect(meter:Step(0, true)).toBe(false)

		meter:Step(1, false)
		expect(meter:Step(0.1, true)).toBe(true)
	end)
end)

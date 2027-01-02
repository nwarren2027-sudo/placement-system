--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const DayNightSharedService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/DayNightSystem/SystemPackage/DayNightSharedService"
)

describe("DayNightSharedService", function()
	it("starts the first day in the morning", function()
		expect(DayNightSharedService:GetClockTime(1000, 1000)).toBe(9)
	end)

	it("passes one hour each real minute", function()
		expect(DayNightSharedService:GetClockTime(1060, 1000)).toBeCloseTo(10, 5)
	end)

	it("starts again at midnight", function()
		expect(DayNightSharedService:GetClockTime(1000 + 16 * 60, 1000)).toBeCloseTo(1, 5)
	end)

	it("counts late evening and early morning as night", function()
		expect(DayNightSharedService:IsNight(22)).toBe(true)
		expect(DayNightSharedService:IsNight(3)).toBe(true)
		expect(DayNightSharedService:IsNight(12)).toBe(false)
	end)
end)

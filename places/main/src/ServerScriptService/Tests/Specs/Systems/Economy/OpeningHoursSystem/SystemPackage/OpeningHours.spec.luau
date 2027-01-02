--!strict
const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const OpeningHours = require(
	"@game/ServerScriptService/Modules/Systems/Economy/OpeningHoursSystem/SystemPackage/OpeningHours"
)

describe("OpeningHours", function()
	it.each({
		{ opens = 7, closes = 23, clock = 6.99, isOpen = false },
		{ opens = 7, closes = 23, clock = 7, isOpen = true },
		{ opens = 7, closes = 23, clock = 23, isOpen = false },
		-- Past midnight.
		{ opens = 6, closes = 1, clock = 0.5, isOpen = true },
		{ opens = 6, closes = 1, clock = 1, isOpen = false },
		{ opens = 6, closes = 1, clock = 23.9, isOpen = true },
	})("from $opens to $closes, is open at $clock: $isOpen", function(case)
		local hours = { Opens = case.opens, Closes = case.closes }

		expect(OpeningHours.isOpen(hours, case.clock)).toBe(case.isOpen)
	end)

	it.each({
		{ hour = 0, text = "12 AM" },
		{ hour = 7, text = "7 AM" },
		{ hour = 12, text = "12 PM" },
		{ hour = 23, text = "11 PM" },
	})("writes hour $hour as $text", function(case)
		expect(OpeningHours.format(case.hour)).toBe(case.text)
	end)
end)

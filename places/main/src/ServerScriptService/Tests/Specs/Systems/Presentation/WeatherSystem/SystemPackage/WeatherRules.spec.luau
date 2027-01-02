--!strict
const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const WeatherRules = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/WeatherSystem/SystemPackage/WeatherRules"
)

describe("WeatherRules", function()
	it.each({
		{ from = "Clear", roll = 0, to = "Cloudy" },
		{ from = "Clear", roll = 0.8, to = "Mist" },
		{ from = "Rain", roll = 0.59, to = "Cloudy" },
		{ from = "Rain", roll = 0.61, to = "Storm" },
		-- Rounding can leave a roll just past the last chance.
		{ from = "Mist", roll = 1, to = "Clear" },
	})("goes from $from to $to on a roll of $roll", function(case)
		expect(WeatherRules.getNext(case.from, case.roll)).toBe(case.to)
	end)

	it("gives every weather chances that add up to 1", function()
		local wrong = {}
		for weather, step in WeatherRules.Steps do
			local sum = 0
			for _, choice in step.Next do
				sum += choice.Chance
			end
			if math.abs(sum - 1) > 1e-6 then
				table.insert(wrong, weather)
			end
		end

		expect(wrong).toEqual({})
	end)
end)

--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const WorkoutRules = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PrisonSystem/SystemPackage/WorkoutRules"
)

describe("WorkoutRules", function()
	it("counts a lift in the middle of the bar, on the way there and back", function()
		local sweep = WorkoutRules.SweepSeconds[1]
		local results = {}
		for _, share in { 0, 0.3, 0.5, 1, 1.5, 1.7 } do
			table.insert(results, WorkoutRules.isGood(0, share * sweep))
		end

		expect(results).toEqual({ false, false, true, false, true, false })
	end)
end)

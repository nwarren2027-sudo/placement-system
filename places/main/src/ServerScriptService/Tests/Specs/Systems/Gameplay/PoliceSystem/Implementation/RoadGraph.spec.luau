--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const RoadGraph = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PoliceSystem/Implementation/RoadGraph"
)

const WIDTH = 40
-- One road east, and one north across its middle.
const CROSSING = { { WIDTH, 0, 0, 600, 0 }, { WIDTH, 300, -300, 300, 300 } }

describe("RoadGraph", function()
	it("turns from one road onto another, keeping to the right-hand lane", function()
		local nodes = RoadGraph.build(CROSSING, function()
			return 0
		end)

		local route = RoadGraph.findRoute(nodes, Vector3.zero, Vector3.new(300, 0, 300)) :: any

		-- Driving east, the right side is +Z. Driving toward +Z, it is -X.
		expect(route[2].Z).toBeCloseTo(WIDTH / 4)
		expect(route[#route - 1].X).toBeCloseTo(300 - WIDTH / 4)
	end)

	it("doesn't drive off a bridge onto the road under it", function()
		-- From above, the bridge hides the eastern road where they cross.
		local nodes = RoadGraph.build(CROSSING, function(x)
			return if math.abs(x - 300) <= 20 then 20 else 0
		end)

		expect(RoadGraph.findRoute(nodes, Vector3.zero, Vector3.new(300, 20, 300))).toBeNil()
	end)
end)

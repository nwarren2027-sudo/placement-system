--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const WalkGraph = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/CityLifeSystem/SystemPackage/WalkGraph"
)

const WIDTH, WALK = 40, 25
-- One street east, one north across its middle, and a highway with no sidewalk.
const CROSSING = {
	{ WIDTH, 0, 0, 600, 0 },
	{ WIDTH, 300, -300, 300, 300 },
	{ 80, 0, 150, 600, 150 },
}

local function build(): { WalkGraph.Node }
	return WalkGraph.build(CROSSING, { [WIDTH] = WALK })
end

describe("WalkGraph", function()
	it("keeps people beside the lanes", function()
		local onStreet = {}
		for _, node in build() do
			local place = node.Position
			if math.abs(place.Z) < WIDTH / 2 or math.abs(place.X - 300) < WIDTH / 2 then
				table.insert(onStreet, place)
			end
		end

		expect(onStreet).toEqual({})
	end)

	it("leads from every sidewalk to every other, around corners and across streets", function()
		local nodes = build()

		local reached = { [nodes[1]] = true } :: { [WalkGraph.Node]: boolean? }
		local open, count = { nodes[1] }, 1
		while #open > 0 do
			for _, node in (table.remove(open) :: WalkGraph.Node).Links do
				if not reached[node] then
					reached[node] = true
					count += 1
					table.insert(open, node)
				end
			end
		end

		expect(count).toBe(#nodes)
	end)
end)

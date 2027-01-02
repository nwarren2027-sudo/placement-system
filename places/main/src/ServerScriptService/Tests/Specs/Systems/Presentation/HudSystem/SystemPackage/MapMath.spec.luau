--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const MapMath = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/MapMath"
)

-- A 100-stud square mainland and, 200 studs east of it, a 100-stud square island.
const DATA: MapMath.MapData = {
	Land = {
		{ 0, 0, 0, 100, 0, 100, 100, 0, 100, 0, 0 },
		{ 0, 300, 0, 400, 0, 400, 100, 300, 100, 300, 0 },
	},
	LandNames = { "", "Island" },
	Water = {},
	Roads = {},
	Districts = {
		{ Name = "North", X = 50, Z = 0, Radius = 20 },
		{ Name = "South", X = 50, Z = 100, Radius = 20 },
	},
	Places = {},
}

describe("MapMath", function()
	it("names the district or island a position is in, and no name over water", function()
		expect(MapMath.getAreaName(DATA, Vector2.new(50, 10))).toBe("North")
		expect(MapMath.getAreaName(DATA, Vector2.new(50, 90))).toBe("South")
		expect(MapMath.getAreaName(DATA, Vector2.new(350, 50))).toBe("Island")
		expect(MapMath.getAreaName(DATA, Vector2.new(200, 50))).toBeNil()
	end)

	it("puts what is ahead of a turned map at its top", function()
		-- Facing east, something 50 studs east is straight up, a quarter of the map away.
		local view = { Center = Vector2.zero, Span = 200, Aspect = 2, Heading = math.pi / 2 }

		local point = MapMath.toScreen(view, Vector2.new(50, 0))

		expect(point.X).toBeCloseTo(0.5)
		expect(point.Y).toBeCloseTo(0.25)
	end)

	it("finds the place under a tap", function()
		local view = { Center = Vector2.new(10, 20), Span = 300, Aspect = 1.7, Heading = 0.6 }

		local position = MapMath.toWorld(view, MapMath.toScreen(view, Vector2.new(-70, 45)))

		expect(position.X).toBeCloseTo(-70, 1)
		expect(position.Y).toBeCloseTo(45, 1)
	end)

	it("keeps a marker for a place off the map on the edge toward it", function()
		local point = MapMath.clampToEdge(Vector2.new(2.5, 0.5), 0.1)

		expect(point.X).toBeCloseTo(0.9)
		expect(point.Y).toBeCloseTo(0.5)
	end)
end)

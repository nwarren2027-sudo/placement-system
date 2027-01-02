--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const Wear =
	require("@game/ServerScriptService/Modules/Systems/Gameplay/TuningSystem/SystemPackage/Wear")

local function getLoss(before: Vector3, after: Vector3, seconds: number): number
	return (Wear.step(0, before, after, seconds))
end

describe("Wear", function()
	it.each({
		{ name = "hard braking", before = 100, after = 88, seconds = 0.05 },
		{ name = "braking across a gap in updates", before = 100, after = 52, seconds = 0.25 },
		{ name = "a curb", before = 40, after = 20, seconds = 0.03 },
	})("doesn't count $name as a crash", function(row)
		const before, after = Vector3.zAxis * row.before, Vector3.zAxis * row.after

		expect(getLoss(before, after, row.seconds)).toBeLessThan(0.1)
	end)

	it("doesn't count a landing as a crash", function()
		expect(getLoss(Vector3.yAxis * -120, Vector3.zero, 0.03)).toBeLessThan(0.1)
	end)

	it("costs more the harder the crash, and never the whole car", function()
		const light = getLoss(Vector3.zAxis * 60, Vector3.zero, 0.03)
		const heavy = getLoss(Vector3.zAxis * 130, Vector3.zero, 0.03)
		const absurd = getLoss(Vector3.zAxis * 1e6, Vector3.zero, 0.03)

		expect(light).toBeGreaterThan(1)
		expect(heavy).toBeGreaterThan(light)
		expect(absurd).toBeLessThan(100)
	end)

	it("counts a crash the same however many updates it arrives in", function()
		const atOnce = getLoss(Vector3.zAxis * 120, Vector3.zero, 0.08)
		local spread, jolt = 0, 0
		for index = 1, 5 do
			const before = Vector3.zAxis * (120 - (index - 1) * 24)
			const loss, newJolt = Wear.step(jolt, before, before - Vector3.zAxis * 24, 0.016)
			spread += loss
			jolt = newJolt
		end

		expect(spread).toBeCloseTo(atOnce, 1)
	end)

	it("wears a car down with distance", function()
		const velocity = Vector3.zAxis * 100

		expect(getLoss(velocity, velocity, 10)).toBeGreaterThan(0)
	end)
end)

--!strict
const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const VehiclePhysics = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/SystemPackage/VehiclePhysics"
)

const HANDLING: VehiclePhysics.Handling = {
	Mass = 300,
	TopSpeed = 100,
	ReverseSpeed = 20,
	Acceleration = 40,
	Braking = 80,
	Grip = 1,
	SteerAngle = 30,
	Drive = "Rear",
	Sag = 0.5,
}

describe("VehiclePhysics", function()
	it.each({
		{ name = "pulls hardest from a stop", speed = 0, throttle = 1, expected = 40 },
		{ name = "stops pulling at top speed", speed = 100, throttle = 1, expected = 0 },
		{ name = "stops pulling past top speed", speed = 130, throttle = 1, expected = 0 },
		{ name = "stops pulling at reverse speed", speed = -20, throttle = -1, expected = 0 },
		{ name = "brakes when reverse is pressed", speed = 50, throttle = -1, expected = -80 },
		{ name = "brakes when rolling backward", speed = -10, throttle = 1, expected = 80 },
	})("$name", function(row)
		const acceleration = VehiclePhysics.getAcceleration(HANDLING, row.speed, row.throttle)

		expect(acceleration).toBeCloseTo(row.expected)
	end)

	it("drives better with upgrades, worse when worn, and still moves when wrecked", function()
		const stock = { Engine = 0, Brakes = 0, Tires = 0, Condition = 100 }
		const best = { Engine = 3, Brakes = 3, Tires = 3, Condition = 100 }
		const wrecked = { Engine = 0, Brakes = 0, Tires = 0, Condition = 0 }

		const upgraded = VehiclePhysics.tune(HANDLING, best)
		const slow = VehiclePhysics.tune(HANDLING, wrecked)

		expect(VehiclePhysics.tune(HANDLING, stock)).toEqual(HANDLING)
		for _, key in { "Acceleration", "TopSpeed", "Braking", "Grip" } do
			expect((upgraded :: any)[key]).toBeGreaterThan((HANDLING :: any)[key])
		end
		expect(slow.TopSpeed).toBeLessThan(HANDLING.TopSpeed)
		expect(slow.TopSpeed).toBeGreaterThan(20)
		expect(slow.Acceleration).toBeGreaterThan(0)
	end)

	it("slows a car down when no pedal is pressed", function()
		expect(VehiclePhysics.getAcceleration(HANDLING, 50, 0)).toBeLessThan(0)
		expect(VehiclePhysics.getAcceleration(HANDLING, -20, 0)).toBeGreaterThan(0)
	end)

	it("turns the wheels fully when stopped and less at speed", function()
		const still = VehiclePhysics.getSteerAngle(HANDLING, 0, 1)
		const fast = VehiclePhysics.getSteerAngle(HANDLING, 100, 1)

		expect(math.deg(still)).toBeCloseTo(30)
		expect(fast).toBeGreaterThan(0)
		expect(fast).toBeLessThan(still / 2)
	end)

	it("settles on its springs at high and low frame rates", function()
		const bouncing = {}
		for _, deltaTime in { 1 / 240, 1 / 60, 1 / 30, 1 / 10 } do
			local lift, velocity = 0.3, 0
			for _ = 1, 5 / deltaTime do
				const load = VehiclePhysics.getLoad(HANDLING, 75, lift, velocity, deltaTime)
				velocity += (load / 75 - workspace.Gravity) * deltaTime
				lift -= velocity * deltaTime
			end
			if math.abs(lift) > 0.01 or math.abs(velocity) > 0.1 then
				table.insert(bouncing, `{math.round(1 / deltaTime)} frames per second`)
			end
		end

		expect(bouncing).toEqual({})
	end)
end)

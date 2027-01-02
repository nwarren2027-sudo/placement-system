--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const SignalClock = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/CityLifeSystem/SystemPackage/SignalClock"
)

describe("SignalClock", function()
	it("never lets crossing streets go at once, and treats both directions alike", function()
		local wrong = {}
		for angle = 0, 170, 10 do
			local heading = CFrame.Angles(0, math.rad(angle), 0).LookVector
			local across = Vector3.new(-heading.Z, 0, heading.X)
			for second = 0, 59 do
				local light = SignalClock.getLight(second + 0.5, heading)
				local isSafe = light == "Red" or SignalClock.getLight(second + 0.5, across) == "Red"
				if not isSafe or light ~= SignalClock.getLight(second + 0.5, -heading) then
					table.insert(wrong, `{angle} at {second}`)
				end
			end
		end

		expect(wrong).toEqual({})
	end)
end)

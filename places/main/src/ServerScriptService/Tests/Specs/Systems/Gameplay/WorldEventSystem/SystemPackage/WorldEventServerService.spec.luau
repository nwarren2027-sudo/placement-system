--!strict
const ReplicatedStorage = game:GetService("ReplicatedStorage")

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const afterEach = JestGlobals.afterEach
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const WorldEventServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/WorldEventSystem/SystemPackage/WorldEventServerService"
) :: any

describe("WorldEventServerService", function()
	local running = {} :: { [string]: boolean? }

	local function createEvent(name: string, isPossible: boolean)
		return {
			Begin = function()
				running[name] = isPossible or nil
				return if isPossible
					then { Title = name, Icon = "", Text = "", Seconds = 60 }
					else nil
			end,
			End = function()
				running[name] = nil
			end,
		}
	end

	beforeEach(function()
		jest.useFakeTimers()
		WorldEventServerService:Configure({
			Events = {
				Party = createEvent("Party", true),
				Parcels = createEvent("Parcels", true),
				Never = createEvent("Never", false),
			},
			Announce = function() end,
		})
	end)

	afterEach(function()
		WorldEventServerService:Finish("")
		jest.useRealTimers()
	end)

	it("runs one event at a time, and tells clients which", function()
		expect(WorldEventServerService:Begin("Party")).toBe(true)
		expect(WorldEventServerService:Begin("Parcels")).toBe(false)

		expect(running).toEqual({ Party = true })
		expect((ReplicatedStorage :: any).CityEvent:GetAttribute("Id")).toBe("Party")
	end)

	it("cleans an event up when its time is over", function()
		WorldEventServerService:Begin("Party")

		jest.advanceTimersByTime(61000)

		expect(running).toEqual({})
		expect(ReplicatedStorage:FindFirstChild("CityEvent")).toBeNil()
	end)

	it("doesn't end the next event when an earlier one would have ended", function()
		WorldEventServerService:Begin("Party")
		jest.advanceTimersByTime(30000)
		WorldEventServerService:Finish("")
		WorldEventServerService:Begin("Parcels")

		jest.advanceTimersByTime(40000)

		expect(running).toEqual({ Parcels = true })
	end)

	it("starts nothing when it isn't the time for it", function()
		expect(WorldEventServerService:Begin("Never")).toBe(false)
		expect(WorldEventServerService:GetCurrent()).toBeNil()
	end)
end)

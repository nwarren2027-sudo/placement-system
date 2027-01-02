--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const afterEach = JestGlobals.afterEach
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const PACKAGE = game.ServerScriptService.Modules.Systems.Gameplay.JobSystem.SystemPackage
jest.mock(PACKAGE.JobNetwork, function()
	local remote = { FireClient = function() end }
	return { Changed = remote, Opened = remote, Request = remote }
end)

const JobServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/SystemPackage/JobServerService"
) :: any

const BOARD = Vector3.new(0, 9000, 0)
const FAR = BOARD + Vector3.new(500, 0, 0)
const PAY, TIP = 100, 30
-- Longer than any wait for a bite, in milliseconds.
const LONGEST_BITE = 8100

local player: any
local root: Part
local steps: { any }
local tipSeconds = nil :: number?
local finish = nil :: (() -> boolean)?
local earned: { number }
local vehicle: Model
local lentCount = 0
local driven = nil :: Vector3?
local speed = 0

local function use(kind: string?, position: Vector3?, seconds: number?)
	return {
		Kind = kind or "Use",
		Text = "",
		Place = "",
		Position = position or BOARD,
		Seconds = seconds,
	}
end

local function createPlayer(): any
	local character = Instance.new("Model")
	Instance.new("Humanoid").Parent = character
	root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = BOARD
	root.Parent = character
	return { Character = character }
end

local function start(newSteps: { any })
	steps = newSteps
	JobServerService:OpenBoard(player, BOARD)
	expect(JobServerService:StartShift(player, "Job")).toBeNil()
end

local function getIndex(): number?
	local shift = JobServerService:GetShift(player)
	return shift and shift.Index
end

describe("JobServerService", function()
	beforeEach(function()
		jest.useFakeTimers()
		player = createPlayer()
		vehicle = Instance.new("Model")
		vehicle.Parent = player.Character
		finish = nil
		earned, tipSeconds, lentCount, driven, speed = {}, nil, 0, nil, 0
		JobServerService:Configure({
			CreatePlan = function(_, jobId): any
				if jobId == "Errand" then
					return nil
				end
				return {
					Steps = steps,
					Pay = PAY,
					Tip = TIP,
					TipSeconds = tipSeconds,
					Finish = finish,
				}
			end,
			LendVehicle = function()
				lentCount += 1
				return vehicle
			end,
			TakeVehicle = function()
				lentCount -= 1
			end,
			GetDriven = function()
				return driven, speed
			end,
			ShowStep = function() end,
			ShowPhase = function() end,
			ClearRun = function() end,
			Pay = function(_, _, amount)
				table.insert(earned, amount)
				return true
			end,
			Notify = function() end,
		})
	end)

	afterEach(function()
		JobServerService:Quit(player)
		player.Character:Destroy()
		jest.useRealTimers()
	end)

	it("pays once a run is over, then starts an unpaid one", function()
		start({ use(), use() })

		JobServerService:UseSpot(player)
		const earnedHalfway = #earned
		JobServerService:UseSpot(player)

		expect(earnedHalfway).toBe(0)
		expect(earned).toEqual({ PAY })
		expect(getIndex()).toBe(1)
	end)

	it("ends a run that is past its limit, unpaid, and says so once", function()
		JobServerService:Start()
		local endings = 0
		local function startPlan(limitSeconds: number)
			JobServerService:StartPlan(player, "Errand", {
				Steps = { use() },
				Pay = PAY,
				LimitSeconds = limitSeconds,
				Ended = function()
					endings += 1
				end,
			})
			jest.advanceTimersByTime(600)
		end

		startPlan(60)
		local endingsInTime = endings
		JobServerService:Quit(player)
		-- The limit is in server time, which a spec can't move, so this one starts out late.
		startPlan(-1)
		JobServerService:UseSpot(player)

		expect(endingsInTime).toBe(0)
		expect(endings).toBe(2)
		expect(earned).toEqual({})
	end)

	it("counts timed work once, however often it is started", function()
		start({ use("Use", nil, 3), use(), use() })

		for _ = 1, 5 do
			JobServerService:UseSpot(player)
		end
		const indexBefore = getIndex()
		jest.advanceTimersByTime(3000)

		expect(indexBefore).toBe(1)
		expect(getIndex()).toBe(2)
	end)

	it("doesn't finish timed work for someone who left", function()
		start({ use("Use", nil, 3), use() })
		JobServerService:UseSpot(player)

		root.Position = FAR
		jest.advanceTimersByTime(3000)

		expect(getIndex()).toBe(1)
	end)

	it("refuses a step from far away", function()
		start({ use(), use() })
		root.Position = FAR

		JobServerService:UseSpot(player)

		expect(getIndex()).toBe(1)
	end)

	it("refuses someone who got to a step faster than any car could", function()
		start({ use("Use", FAR), use() })
		root.Position = FAR

		JobServerService:UseSpot(player)

		expect(getIndex()).toBe(1)
	end)

	it("only starts work at a job board", function()
		steps = { use() }
		const unopened = JobServerService:StartShift(player, "Job")
		JobServerService:OpenBoard(player, BOARD)
		root.Position = FAR
		const tooFar = JobServerService:StartShift(player, "Job")

		expect(unopened).never.toBeNil()
		expect(tooFar).never.toBeNil()
		expect(getIndex()).toBeNil()
	end)

	it("takes the vehicle back without pay when someone quits", function()
		start({ use("Use", nil, 3) })
		JobServerService:UseSpot(player)

		JobServerService:Quit(player)
		jest.advanceTimersByTime(3000)

		expect(lentCount).toBe(0)
		expect(earned).toEqual({})
	end)

	it("lends one vehicle to someone who changes jobs", function()
		start({ use() })
		start({ use() })

		expect(lentCount).toBe(1)
	end)

	it("adds the tip only to a run done in time", function()
		tipSeconds = 100
		start({ use() })
		JobServerService:UseSpot(player)
		JobServerService:Quit(player)
		tipSeconds = -1
		start({ use() })
		JobServerService:UseSpot(player)

		expect(earned).toEqual({ PAY + TIP, PAY })
	end)

	it("pays only when what the run was for could be handed over", function()
		finish = function()
			return false
		end
		start({ use() })
		JobServerService:UseSpot(player)
		const earnedWithout = #earned
		const indexAfter = getIndex()
		finish = function()
			return true
		end
		start({ use() })
		JobServerService:UseSpot(player)

		expect(earnedWithout).toBe(0)
		expect(indexAfter).toBeNil()
		expect(earned).toEqual({ PAY })
	end)

	it("catches a fish only during a bite", function()
		start({ use("Fish"), use() })

		JobServerService:UseSpot(player)
		JobServerService:UseSpot(player)
		const afterTooSoon = getIndex()
		JobServerService:UseSpot(player)
		jest.advanceTimersByTime(LONGEST_BITE + JobServerService.ReelSeconds * 1000)
		const afterTooLate = getIndex()
		JobServerService:UseSpot(player)
		while JobServerService:GetShift(player).Phase == "Waiting" do
			jest.advanceTimersByTime(100)
		end
		JobServerService:UseSpot(player)

		expect({ afterTooSoon, afterTooLate }).toEqual({ 1, 1 })
		expect(getIndex()).toBe(2)
	end)

	it("finishes a drive when the work vehicle stops at the place", function()
		start({ use("Drive"), use() })
		JobServerService:Start()

		driven, speed = BOARD, 60
		jest.advanceTimersByTime(600)
		const whileMoving = getIndex()
		driven, speed = FAR, 0
		jest.advanceTimersByTime(600)
		const elsewhere = getIndex()
		driven = BOARD
		jest.advanceTimersByTime(600)

		expect({ whileMoving, elsewhere }).toEqual({ 1, 1 })
		expect(getIndex()).toBe(2)
	end)

	it("ends the shift of someone who dies", function()
		start({ use(), use() })
		JobServerService:Start()

		player.Character.Humanoid.Health = 0
		jest.advanceTimersByTime(600)

		expect(getIndex()).toBeNil()
		expect(lentCount).toBe(0)
		expect(earned).toEqual({})
	end)

	it("runs a plan without a vehicle once, and pays nothing for it", function()
		local finishes = 0
		JobServerService:StartPlan(player, "Errand", {
			Steps = { use(), use() },
			Pay = 0,
			Tip = 0,
			Finish = function()
				finishes += 1
				return true
			end,
		})

		JobServerService:UseSpot(player)
		JobServerService:UseSpot(player)
		JobServerService:UseSpot(player)

		expect(finishes).toBe(1)
		expect(earned).toEqual({})
		expect(getIndex()).toBeNil()
	end)
end)

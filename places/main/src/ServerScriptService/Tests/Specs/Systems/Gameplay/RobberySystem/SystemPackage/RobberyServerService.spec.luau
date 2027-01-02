--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const afterEach = JestGlobals.afterEach
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

local view: any

const PACKAGE = game.ServerScriptService.Modules.Systems.Gameplay.RobberySystem.SystemPackage
jest.mock(PACKAGE.RobberyNetwork, function()
	return {
		Changed = {
			FireClient = function(_, _, newView)
				view = newView
			end,
		},
		Request = { OnServerEvent = { Connect = function() end } },
	}
end)

const RobberyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/RobberySystem/SystemPackage/RobberyServerService"
) :: any

const REWARD = 900
-- Longer than any pattern is shown, in milliseconds.
const SHOWN = 5000
const PLAYER_COOLDOWN, PLACE_COOLDOWN = 10 * 60, 15 * 60

local player: any
local root: Part
local state: any
local place: any
local problem: string?
local getaway: { Take: number, End: (isDone: boolean) -> () }?
local stages = {} :: { string }
local now = 0

RobberyServerService:ObserveStage(function(_, _, stage)
	table.insert(stages, stage)
end)

-- Answers the pattern on the screen, or something else.
local function answer(isRight: boolean)
	jest.advanceTimersByTime(SHOWN)
	local pattern: { number } = table.clone(view.Pattern)
	if not isRight then
		pattern[1] = pattern[1] % 4 + 1
	end
	RobberyServerService:Answer(player, pattern)
end

describe("RobberyServerService", function()
	beforeEach(function()
		jest.useFakeTimers()
		now += 24 * 60 * 60
		jest.setSystemTime(now)
		local character = Instance.new("Model")
		Instance.new("Humanoid").Parent = character
		root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Parent = character
		player = { Character = character, DisplayName = "Tester" }
		state = { NextRobberyAt = 0 }
		place = {
			Id = `Store{now}`,
			Name = "Store",
			Position = Vector3.zero,
			Reward = REWARD,
			RoundCount = 3,
			Seconds = 50,
		}
		problem, getaway, view, stages = nil, nil, nil, {}
		RobberyServerService:Configure({
			FindPlace = function()
				return place
			end,
			GetProblem = function()
				return problem
			end,
			GetState = function()
				return state
			end,
			StartGetaway = function(_, _, take, onEnded)
				getaway = { Take = take, End = onEnded }
				return true
			end,
			Notify = function() end,
			OnChanged = function() end,
		})
		RobberyServerService:Start()
	end)

	afterEach(function()
		RobberyServerService:Stop(player)
		if getaway then
			getaway.End(false)
		end
		player.Character:Destroy()
		jest.useRealTimers()
	end)

	it("pays the full reward once, for every pattern and a clean getaway", function()
		RobberyServerService:Begin(player)
		for _ = 1, 3 do
			answer(true)
		end
		local taken = getaway and getaway.Take
		local wasRobbing = RobberyServerService:IsRobbing(player)
		if getaway then
			getaway.End(true)
		end

		expect(taken).toBe(REWARD)
		expect(wasRobbing).toBe(true)
		expect(RobberyServerService:IsRobbing(player)).toBe(false)
		expect(stages).toEqual({ "Started", "Escaped" })
	end)

	it("lets a player run early, with only what they have", function()
		RobberyServerService:Begin(player)
		answer(true)
		RobberyServerService:Stop(player)

		expect(getaway and getaway.Take).toBe(REWARD / 3)
	end)

	it("gives nothing for answers that are wrong, early, or not a pattern", function()
		RobberyServerService:Begin(player)
		RobberyServerService:Answer(player, view.Pattern)
		jest.advanceTimersByTime(SHOWN)
		for _, bad in { {}, { "1" }, "1234", 0 / 0 } :: { any } do
			RobberyServerService:Answer(player, bad)
			jest.advanceTimersByTime(SHOWN)
		end
		RobberyServerService:Stop(player)

		expect(getaway).toBeNil()
		expect(stages).toEqual({ "Started", "Failed" })
	end)

	it("fails when time runs out, sooner after a wrong answer", function()
		RobberyServerService:Begin(player)
		answer(true)
		answer(false)
		local before = #stages
		-- 50 seconds, less the 10 used so far and the 5 that the mistake cost.
		jest.advanceTimersByTime(34 * 1000)
		local atThirtyFour = #stages
		jest.advanceTimersByTime(2 * 1000)

		expect(atThirtyFour).toBe(before)
		expect(stages).toEqual({ "Started", "Failed" })
		expect(getaway).toBeNil()
	end)

	it("fails when the player leaves the till or is knocked out", function()
		RobberyServerService:Begin(player)
		answer(true)
		root.Position = Vector3.new(40, 0, 0)
		jest.advanceTimersByTime(1000)

		expect(stages).toEqual({ "Started", "Failed" })
		expect(getaway).toBeNil()
	end)

	it("makes the player and the store wait, even after a failure", function()
		RobberyServerService:Begin(player)
		RobberyServerService:Stop(player)
		RobberyServerService:Begin(player)
		jest.setSystemTime(now + PLAYER_COOLDOWN + 10)
		RobberyServerService:Begin(player)
		local early = table.clone(stages)
		jest.setSystemTime(now + PLACE_COOLDOWN + 10)
		RobberyServerService:Begin(player)

		expect(early).toEqual({ "Started", "Failed" })
		expect(#stages).toBe(3)
	end)

	it("doesn't start, or use up the wait, when something is in the way", function()
		problem = "No"
		expect(RobberyServerService:Begin(player)).toBe("No")
		problem = nil
		expect(RobberyServerService:Begin(player)).toBeNil()
		expect(stages).toEqual({ "Started" })
	end)
end)

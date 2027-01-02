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
local partner: any
local crew = {} :: { any }
local states = {} :: { [any]: any }
local place: any
local problem: string?
local getaway: { Take: number, End: (isDone: boolean) -> () }?
local getawayCount = 0
local scene: string?
local stages = {} :: { string }
local now = 0

RobberyServerService:ObserveStage(function(_, _, stage)
	table.insert(stages, stage)
end)

local function createPlayer(name: string): any
	local character = Instance.new("Model")
	Instance.new("Humanoid").Parent = character
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Parent = character
	return { Character = character, DisplayName = name, UserId = #name }
end

-- Repeats the pattern on the screen, taking turns, or presses a wrong shape.
local function answer(isRight: boolean)
	jest.advanceTimersByTime(SHOWN)
	for index, shape in table.clone(view.Pattern) :: { number } do
		if not isRight then
			shape = shape % 4 + 1
		end
		local turn = (index + view.Round - 2) % #view.Crew + 1
		RobberyServerService:Press(crew[turn], shape)
		if not isRight then
			return
		end
	end
end

describe("RobberyServerService", function()
	beforeEach(function()
		jest.useFakeTimers()
		now += 24 * 60 * 60
		jest.setSystemTime(now)
		player, partner = createPlayer("Tester"), createPlayer("Partner")
		crew = { player }
		states = { [player] = { NextRobberyAt = 0 }, [partner] = { NextRobberyAt = 0 } }
		place = {
			Id = `Store{now}`,
			Name = "Store",
			Position = Vector3.zero,
			Reward = REWARD,
			RoundCount = 3,
			FirstLength = 3,
			Seconds = 50,
			MinCrew = 1,
			MaxCrew = 1,
			Cooldown = PLACE_COOLDOWN,
		}
		problem, getaway, getawayCount, view, stages, scene = nil, nil, 0, nil, {}, nil
		RobberyServerService:Configure({
			FindPlace = function()
				return place
			end,
			GetProblem = function()
				return problem
			end,
			GetState = function(member)
				return states[member]
			end,
			StartGetaway = function(_, _, take, onEnded)
				getaway = { Take = take, End = onEnded }
				getawayCount += 1
				return true
			end,
			SetScene = function(_, newScene)
				scene = newScene
			end,
			Notify = function() end,
			OnChanged = function() end,
		})
		RobberyServerService:Start()
	end)

	afterEach(function()
		for _, member in { player, partner } do
			RobberyServerService:Stop(member)
			member.Character:ClearAllChildren()
		end
		-- A crew in a vault is only out once the next check finds them gone.
		jest.advanceTimersByTime(1000)
		if getaway then
			getaway.End(false)
		end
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
		expect(stages).toEqual({ "Started", "Fled", "Escaped" })
	end)

	it("lets a player run early, with only what they have", function()
		RobberyServerService:Begin(player)
		answer(true)
		RobberyServerService:Stop(player)

		expect(getaway and getaway.Take).toBe(REWARD / 3)
	end)

	it("gives nothing for presses that are wrong, early, or not a shape", function()
		RobberyServerService:Begin(player)
		for _, shape in table.clone(view.Pattern) :: { number } do
			RobberyServerService:Press(player, shape)
		end
		jest.advanceTimersByTime(SHOWN)
		for _, bad in { {}, "1", 0 / 0, 5 } :: { any } do
			RobberyServerService:Press(player, bad)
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
		player.Character.HumanoidRootPart.Position = Vector3.new(40, 0, 0)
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

	describe("with a crew", function()
		beforeEach(function()
			place.MinCrew, place.MaxCrew = 2, 2
			crew = { player, partner }
			RobberyServerService:Join(player, place)
		end)

		it("starts only for the leader, with enough players", function()
			local alone = RobberyServerService:Begin(player)
			RobberyServerService:Join(partner, place)
			RobberyServerService:Begin(partner)
			local wasStarted = RobberyServerService:IsRobbing(player)
			RobberyServerService:Begin(player)

			expect(alone).toEqual(expect.any("string"))
			expect(wasStarted).toBe(false)
			expect(RobberyServerService:IsRobbing(partner)).toBe(true)
			expect(stages).toEqual({ "Started" })
		end)

		it("keeps out a player who is over the limit or still has to wait", function()
			states[partner].NextRobberyAt = now + 60
			expect(RobberyServerService:Join(partner, place)).toEqual(expect.any("string"))
			states[partner].NextRobberyAt = 0
			RobberyServerService:Join(partner, place)
			local third = createPlayer("Third one")
			states[third] = { NextRobberyAt = 0 }
			expect(RobberyServerService:Join(third, place)).toEqual(expect.any("string"))
			expect(#view.Crew).toBe(2)
			third.Character:Destroy()
		end)

		it("pays everyone in full once they have taken turns", function()
			RobberyServerService:Join(partner, place)
			RobberyServerService:Begin(player)
			jest.advanceTimersByTime(SHOWN)
			-- The first shape is the leader's, so the partner can't press it.
			RobberyServerService:Press(partner, view.Pattern[1])
			local typed = view.Typed
			for _ = 1, 3 do
				answer(true)
			end

			expect(typed).toBe(0)
			expect(getawayCount).toBe(2)
			expect(getaway and getaway.Take).toBe(REWARD)
		end)

		it("sends the rest off with the take when one is knocked out", function()
			RobberyServerService:Join(partner, place)
			RobberyServerService:Begin(player)
			answer(true)
			partner.Character.HumanoidRootPart.Position = Vector3.new(40, 0, 0)
			jest.advanceTimersByTime(1000)

			expect(getawayCount).toBe(1)
			expect(getaway and getaway.Take).toBe(REWARD / 3)
			expect(stages).toEqual({ "Started", "Failed", "Fled" })
			expect(RobberyServerService:IsRobbing(partner)).toBe(false)
		end)

		it("goes on when enough players are left", function()
			local third = createPlayer("Third one")
			states[third] = { NextRobberyAt = 0 }
			place.MaxCrew = 3
			RobberyServerService:Join(partner, place)
			RobberyServerService:Join(third, place)
			RobberyServerService:Begin(player)
			RobberyServerService:Stop(third)
			for _ = 1, 3 do
				answer(true)
			end

			expect(getawayCount).toBe(2)
			expect(RobberyServerService:IsRobbing(third)).toBe(false)
			third.Character:Destroy()
		end)

		it("fails for everyone when one leaves before there is a take", function()
			RobberyServerService:Join(partner, place)
			RobberyServerService:Begin(player)
			RobberyServerService:Stop(partner)

			expect(getaway).toBeNil()
			expect(RobberyServerService:IsRobbing(player)).toBe(false)
			expect(states[player].NextRobberyAt > now).toBe(true)
		end)
	end)

	describe("in a bank", function()
		beforeEach(function()
			place.MinCrew, place.MaxCrew, place.RoundCount = 2, 2, 1
			place.Vault = { SwitchSeconds = 40, GrabSeconds = 40, LootCount = 4, Radius = 60 }
			crew = { player, partner }
			RobberyServerService:Join(player, place)
			RobberyServerService:Join(partner, place)
			RobberyServerService:Begin(player)
			answer(true)
		end)

		local function openVault()
			RobberyServerService:UseSpot(player, place, 1)
			RobberyServerService:UseSpot(partner, place, 2)
		end

		local function leave(member: any)
			member.Character.HumanoidRootPart.Position = Vector3.new(70, 0, 0)
			jest.advanceTimersByTime(1000)
		end

		it("opens only when everyone uses their own switch at the same time", function()
			local before = scene
			RobberyServerService:UseSpot(player, place, 1)
			RobberyServerService:UseSpot(partner, place, 1)
			local withSameSwitch = scene
			jest.advanceTimersByTime(7000)
			RobberyServerService:UseSpot(partner, place, 2)
			local afterLongWait = scene
			RobberyServerService:UseSpot(player, place, 1)

			expect({ before, withSameSwitch, afterLongWait }).toEqual({
				"Switch",
				"Switch",
				"Switch",
			})
			expect(scene).toBe("Grab")
		end)

		it("pays each player what was taken by the time they got out", function()
			openVault()
			RobberyServerService:UseSpot(player, place, 1)
			RobberyServerService:UseSpot(partner, place, 1)
			RobberyServerService:UseSpot(partner, place, 2)
			leave(partner)
			local partnerTake = getaway and getaway.Take
			jest.advanceTimersByTime(3000)
			RobberyServerService:UseSpot(player, place, 3)
			leave(player)

			expect(partnerTake).toBe(REWARD / 2)
			expect(getaway and getaway.Take).toBe(REWARD * 3 / 4)
			expect(scene).toBeNil()
		end)

		it("makes a player pack one bag before taking the next", function()
			openVault()
			RobberyServerService:UseSpot(player, place, 1)
			local isTaken = RobberyServerService:UseSpot(player, place, 2)

			expect(isTaken).toBe(false)
			expect(view.Done).toBe(1)
		end)

		it("gives nothing when time runs out inside, or to someone who isn't in on it", function()
			openVault()
			local third = createPlayer("Third one")
			local wasTaken = RobberyServerService:UseSpot(third, place, 1)
			RobberyServerService:UseSpot(player, place, 2)
			jest.advanceTimersByTime(41 * 1000)
			third.Character:Destroy()

			expect(wasTaken).toBe(false)
			expect(getaway).toBeNil()
			expect(RobberyServerService:IsRobbing(player)).toBe(false)
			expect(scene).toBeNil()
		end)
	end)
end)

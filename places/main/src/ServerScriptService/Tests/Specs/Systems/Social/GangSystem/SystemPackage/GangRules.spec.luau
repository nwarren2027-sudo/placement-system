--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const GangRules =
	require("@game/ServerScriptService/Modules/Systems/Social/GangSystem/SystemPackage/GangRules")

const LEADER, UNDERBOSS, CAPTAIN, MEMBER, OTHER = 1, 2, 3, 4, 5
const RANKS = { [UNDERBOSS] = "Underboss", [CAPTAIN] = "Captain", [OTHER] = "Underboss" } :: {
	[number]: GangRules.Rank,
}

local gang: GangRules.Gang

local function getRank(from: GangRules.Gang?, id: number): string?
	local member = from and from.Members[tostring(id)]
	return member and member.Rank
end

local function isRefused(new: GangRules.Gang?, problem: string?): boolean
	return new == nil and problem ~= nil
end

describe("GangRules", function()
	beforeEach(function()
		gang = GangRules.create("a", "Bay Kings", "x", "Teal")
		for id = LEADER, OTHER do
			gang = GangRules.join(gang, id, `P{id}`) :: GangRules.Gang
			if RANKS[id] then
				gang = GangRules.setRank(gang, LEADER, id, RANKS[id]) :: GangRules.Gang
			end
		end
	end)

	it("lets people remove only those below them, from underboss up", function()
		local allowed = {}
		for actor = LEADER, OTHER do
			for target = LEADER, OTHER do
				if GangRules.remove(gang, actor, target) then
					table.insert(allowed, `{actor}>{target}`)
				end
			end
		end

		expect(allowed).toEqual({ "1>2", "1>3", "1>4", "1>5", "2>3", "2>4", "5>3", "5>4" })
	end)

	it("lets an underboss give out only ranks below their own", function()
		expect(getRank(GangRules.setRank(gang, UNDERBOSS, MEMBER, "Captain"), MEMBER)).toBe(
			"Captain"
		)
		expect(isRefused(GangRules.setRank(gang, UNDERBOSS, MEMBER, "Underboss"))).toBe(true)
		expect(isRefused(GangRules.setRank(gang, UNDERBOSS, OTHER, "Member"))).toBe(true)
		expect(isRefused(GangRules.setRank(gang, CAPTAIN, MEMBER, "Captain"))).toBe(true)
		expect(isRefused(GangRules.setRank(gang, UNDERBOSS, MEMBER, "Leader"))).toBe(true)
	end)

	it("keeps exactly one leader when leadership is handed over", function()
		local new = GangRules.setRank(gang, LEADER, MEMBER, "Leader")

		expect(getRank(new, MEMBER)).toBe("Leader")
		expect(getRank(new, LEADER)).toBe("Underboss")
		expect(getRank(gang, LEADER)).toBe("Leader")
	end)

	it("lets a leader go only when alone and the funds are empty", function()
		local alone = GangRules.join(GangRules.create("b", "Solo", "x", "Teal"), 9, "P9")
		local rich = GangRules.transfer(alone :: GangRules.Gang, "t", 9, 50)

		expect(isRefused(GangRules.leave(gang, LEADER))).toBe(true)
		expect(isRefused(GangRules.leave(rich :: GangRules.Gang, 9))).toBe(true)
		expect((GangRules.leave(alone :: GangRules.Gang, 9) :: GangRules.Gang).IsGone).toBe(true)
	end)

	it("takes in no more than twelve", function()
		for id = OTHER + 1, 12 do
			gang = GangRules.join(gang, id, `P{id}`) :: GangRules.Gang
		end

		expect(GangRules.countMembers(gang)).toBe(12)
		expect(isRefused(GangRules.join(gang, 13, "P13"))).toBe(true)
	end)

	it("counts a transfer once, and keeps money from the wrong hands", function()
		gang = GangRules.transfer(gang, "t1", MEMBER, 100) :: GangRules.Gang
		gang = GangRules.transfer(gang, "t1", MEMBER, 100) :: GangRules.Gang

		expect(gang.Funds).toBe(100)
		expect(isRefused(GangRules.transfer(gang, "t2", CAPTAIN, -10))).toBe(true)
		expect(isRefused(GangRules.transfer(gang, "t3", UNDERBOSS, -101))).toBe(true)
		expect(isRefused(GangRules.transfer(gang, "t4", 99, 10))).toBe(true)
		expect((GangRules.transfer(gang, "t5", UNDERBOSS, -100) :: GangRules.Gang).Funds).toBe(0)
	end)
end)

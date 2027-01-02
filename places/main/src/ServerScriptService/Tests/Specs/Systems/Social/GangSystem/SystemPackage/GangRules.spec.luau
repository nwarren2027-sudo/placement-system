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

local function transfer(
	from: GangRules.Gang,
	id: string,
	userId: number,
	amount: number,
	items: { [string]: number }?
): (GangRules.Gang?, string?)
	local change = { Id = id, GangId = from.Id, Amount = amount, Items = items }
	return GangRules.transfer(from, userId, change, 0)
end

-- With a headquarters and no money left.
local function buyBuilding()
	gang = transfer(gang, "price", LEADER, 100) :: GangRules.Gang
	gang = GangRules.buyHeadquarters(gang, LEADER, "Hall", 100) :: GangRules.Gang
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
		local rich = transfer(alone :: GangRules.Gang, "t", 9, 50)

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
		gang = transfer(gang, "t1", MEMBER, 100) :: GangRules.Gang
		gang = transfer(gang, "t1", MEMBER, 100) :: GangRules.Gang

		expect(gang.Funds).toBe(100)
		expect(isRefused(transfer(gang, "t2", CAPTAIN, -10))).toBe(true)
		expect(isRefused(transfer(gang, "t3", UNDERBOSS, -101))).toBe(true)
		expect(isRefused(transfer(gang, "t4", 99, 10))).toBe(true)
		expect((transfer(gang, "t5", UNDERBOSS, -100) :: GangRules.Gang).Funds).toBe(0)
	end)

	it("lets only the leader buy one building, with the gang's money", function()
		expect(isRefused(GangRules.buyHeadquarters(gang, LEADER, "Hall", 100))).toBe(true)
		gang = transfer(gang, "t1", LEADER, 150) :: GangRules.Gang
		expect(isRefused(GangRules.buyHeadquarters(gang, UNDERBOSS, "Hall", 100))).toBe(true)
		gang = GangRules.buyHeadquarters(gang, LEADER, "Hall", 100) :: GangRules.Gang

		expect(gang.Headquarters).toBe("Hall")
		expect(gang.Funds).toBe(50)
		expect(isRefused(GangRules.buyHeadquarters(gang, LEADER, "Court", 10))).toBe(true)
	end)

	it("sells a building only with an empty stash, and keeps the upgrades", function()
		buyBuilding()
		gang = transfer(gang, "t1", LEADER, 30, { Fish = 2 }) :: GangRules.Gang
		gang = GangRules.upgrade(gang, LEADER, "Stash", 1, 30) :: GangRules.Gang

		expect(isRefused(GangRules.sellHeadquarters(gang, LEADER, "Hall", 70))).toBe(true)
		gang = transfer(gang, "t2", LEADER, 0, { Fish = -2 }) :: GangRules.Gang
		expect(isRefused(GangRules.sellHeadquarters(gang, UNDERBOSS, "Hall", 70))).toBe(true)
		gang = GangRules.sellHeadquarters(gang, LEADER, "Hall", 70) :: GangRules.Gang

		expect(gang.Headquarters).toBeNil()
		expect(gang.Funds).toBe(70)
		expect(GangRules.getLevel(gang, "Stash")).toBe(1)
	end)

	it("charges for an upgrade once, however often it is tried", function()
		buyBuilding()
		gang = transfer(gang, "t1", LEADER, 90) :: GangRules.Gang
		expect(isRefused(GangRules.upgrade(gang, CAPTAIN, "Crew", 1, 30))).toBe(true)
		for _ = 1, 2 do
			gang = GangRules.upgrade(gang, UNDERBOSS, "Crew", 1, 30) :: GangRules.Gang
		end

		expect(gang.Funds).toBe(60)
		expect(GangRules.getMaxMembers(gang)).toBe(14)
	end)

	it("opens the stash to the ranks the leader picks", function()
		buyBuilding()
		expect(isRefused(transfer(gang, "t1", MEMBER, 0, { Fish = 1 }))).toBe(true)
		expect(isRefused(GangRules.setPermission(gang, UNDERBOSS, "UseStash", "Member"))).toBe(true)
		expect(isRefused(GangRules.setPermission(gang, LEADER, "Remove", "Member"))).toBe(true)
		gang = GangRules.setPermission(gang, LEADER, "UseStash", "Member") :: GangRules.Gang

		gang = transfer(gang, "t1", MEMBER, 0, { Fish = 1 }) :: GangRules.Gang

		expect(gang.Stash).toEqual({ Fish = 1 })
	end)

	it("moves all of the items or none, and no more than fit", function()
		buyBuilding()
		gang = transfer(gang, "t1", LEADER, 0, { Fish = 49 }) :: GangRules.Gang

		expect(isRefused(transfer(gang, "t2", LEADER, 0, { Rope = 2 }))).toBe(true)
		expect(isRefused(transfer(gang, "t3", LEADER, 0, { Rope = 1, Fish = -50 }))).toBe(true)
		expect(gang.Stash).toEqual({ Fish = 49 })
		gang = transfer(gang, "t4", LEADER, 0, { Rope = 2, Fish = -1 }) :: GangRules.Gang
		expect(gang.Stash).toEqual({ Fish = 48, Rope = 2 })
	end)

	it("keeps a raided gang safe, and its money in place while the raid lasts", function()
		gang = transfer(gang, "start", LEADER, 1000) :: GangRules.Gang
		buyBuilding()
		local raided = GangRules.beRaided(gang, 100, 60, 500) :: GangRules.Gang
		local out = { Id = "out", GangId = gang.Id, Amount = -10 }

		expect(isRefused(GangRules.beRaided(raided, 599, 60, 500))).toBe(true)
		expect(isRefused(GangRules.beRaided(raided, 600, 60, 500))).toBe(false)
		expect(isRefused(GangRules.transfer(raided, LEADER, out, 159))).toBe(true)
		expect(isRefused(GangRules.transfer(raided, LEADER, out, 160))).toBe(false)
	end)

	it("makes a gang wait between raids, and gives up its own safety for one", function()
		buyBuilding()
		local raided = GangRules.beRaided(gang, 100, 60, 500) :: GangRules.Gang

		local raiding = GangRules.startRaid(raided, 200, 300) :: GangRules.Gang

		expect(isRefused(GangRules.startRaid(raiding, 499, 300))).toBe(true)
		expect(isRefused(GangRules.beRaided(raiding, 200, 60, 500))).toBe(false)
	end)
end)

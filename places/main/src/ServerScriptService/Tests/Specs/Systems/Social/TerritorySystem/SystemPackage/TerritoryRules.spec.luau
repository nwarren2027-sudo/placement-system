--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const TerritoryRules = require(
	"@game/ServerScriptService/Modules/Systems/Social/TerritorySystem/SystemPackage/TerritoryRules"
)

const RED = { Id = "Red", Name = "Reds", Emblem = "🦈", Color = "Red" }
const BLUE = { Id = "Blue", Name = "Blues", Emblem = "🌴", Color = "Blue" }
const START = 1000

local function capture(
	holdings: TerritoryRules.Holdings,
	id: string,
	gang: TerritoryRules.Gang,
	now: number
): TerritoryRules.Holdings
	return assert(TerritoryRules.capture(holdings, id, gang, now), "could not capture")
end

describe("TerritoryRules", function()
	it.each({
		{ people = 1, seconds = 90 },
		{ people = 2, seconds = 60 },
		{ people = 3, seconds = 45 },
		{ people = 6, seconds = 45 },
	})("takes $seconds seconds with $people people", function(row: any)
		local none = { Progress = 0 }

		local early = TerritoryRules.step(none, { Red = row.people }, nil, row.seconds - 1)
		local done = TerritoryRules.step(none, { Red = row.people }, nil, row.seconds)

		expect(early.Progress).toBeLessThan(1)
		expect(done.Progress).toBeCloseTo(1)
	end)

	it.each({
		{ case = "a defender", present = { Red = 3, Blue = 1 }, holder = "Blue" } :: any,
		{ case = "a third gang", present = { Red = 3, Green = 1 }, holder = "Blue" },
		{ case = "another gang at a free flag", present = { Red = 3, Green = 1 } },
	})("stands still while $case is there", function(row: any)
		local contest = { GangId = "Red", Progress = 0.5 }

		local new, status = TerritoryRules.step(contest, row.present, row.holder, 10)

		expect(new.Progress).toBe(0.5)
		expect(status).toBe("Blocked")
	end)

	it.each({
		{ case = "nobody is there", present = {}, left = 0.5 } :: any,
		{ case = "the holder is back", present = { Blue = 1 }, left = 2 / 3 },
		{ case = "another gang takes over", present = { Green = 2 }, left = 0.5 },
	})("undoes a capture when $case", function(row: any)
		local contest = { GangId = "Red", Progress = 1 }

		local new = TerritoryRules.step(contest, row.present, "Blue", 30)

		expect(new.Progress).toBeCloseTo(row.left)
		expect(new.GangId).toBe("Red")
	end)

	it("lets a gang start its own capture only once the other's is undone", function()
		local contest = { GangId = "Red", Progress = 0.1 }

		local undone = TerritoryRules.step(contest, { Green = 1 }, nil, 30)
		local own = TerritoryRules.step(undone, { Green = 1 }, nil, 9)

		expect(undone.Progress).toBe(0)
		expect(own.GangId).toBe("Green")
		expect(own.Progress).toBeCloseTo(0.1)
	end)

	it("keeps a captured neighborhood safe until its lock runs out", function()
		local held = capture(TerritoryRules.create(), "A", RED, START)
		local opens = START + TerritoryRules.LockSeconds

		expect(TerritoryRules.capture(held, "A", BLUE, opens - 1)).toBeNil()
		expect(capture(held, "A", BLUE, opens).Holders.A.GangId).toBe("Blue")
	end)

	it("lets a gang hold three at most", function()
		local held = TerritoryRules.create()
		for _, id in { "A", "B", "C" } do
			held = capture(held, id, RED, START)
		end

		expect(TerritoryRules.getObstacle(held, "D", "Red", START)).toBe("Full")
		expect(TerritoryRules.getObstacle(held, "D", "Blue", START)).toBeNil()
	end)

	it("pays each neighborhood once per period, however long the gang was away", function()
		local held = capture(TerritoryRules.create(), "A", RED, START)
		held = capture(held, "B", RED, START)
		held = capture(held, "C", BLUE, START)
		local later = START + TerritoryRules.PaySeconds * 5

		local early = TerritoryRules.collect(held, "Red", START + TerritoryRules.PaySeconds - 1)
		local paid, count = TerritoryRules.collect(held, "Red", later)
		local again = TerritoryRules.collect(assert(paid, "nothing paid"), "Red", later + 1)

		expect(early).toBeNil()
		expect(count).toBe(2)
		expect(again).toBeNil()
	end)

	it("takes over a gang's new look, and frees what a gang held once it is gone", function()
		local held = capture(TerritoryRules.create(), "A", RED, START)
		held = capture(held, "B", BLUE, START)
		local repainted = table.clone(RED)
		repainted.Color = "Gold"

		local changed = TerritoryRules.follow(held, repainted, false)
		local freed = TerritoryRules.follow(held, RED, true)

		expect(TerritoryRules.follow(held, RED, false)).toBeNil()
		expect(changed and changed.Holders.A.Color).toBe("Gold")
		expect(freed and freed.Holders.A).toBeNil()
		expect(freed and freed.Holders.B.GangId).toBe("Blue")
	end)
end)

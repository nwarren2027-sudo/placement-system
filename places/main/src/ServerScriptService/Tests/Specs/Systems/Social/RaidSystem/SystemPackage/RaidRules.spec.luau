--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const RaidRules =
	require("@game/ServerScriptService/Modules/Systems/Social/RaidSystem/SystemPackage/RaidRules")

const NOW = 5000

local function createGang(changes: { [string]: any }?): any
	local gang: { [string]: any } = { Headquarters = "Hall", Funds = 50000 }
	for key, value in changes or {} :: { [string]: any } do
		gang[key] = value
	end
	return gang
end

describe("RaidRules", function()
	it.each({
		{ funds = 50000, value = 1000 },
		{ funds = 250000, value = 5000 },
		{ funds = 9000000, value = 5000 },
	})("puts $value in a crate of a gang with $funds", function(row: any)
		expect(RaidRules.getCrateValue(row.funds)).toBe(row.value)
	end)

	it("lets two gangs with a headquarters raid each other", function()
		expect(RaidRules.getObstacle(createGang(), createGang(), 2, 1, NOW)).toBeNil()
	end)

	it.each({
		{ case = "attackers without a headquarters", attacker = { Headquarters = false } } :: any,
		{ case = "a rival without a headquarters", defender = { Headquarters = false } },
		{ case = "attackers who raided lately", attacker = { RaidReadyAt = NOW + 1 } },
		{ case = "a rival who was raided lately", defender = { SafeUntil = NOW + 1 } },
		{ case = "a rival with little money", defender = { Funds = 9999 } },
		{ case = "a rival who isn't there", defenders = 0 },
		{ case = "more than two attackers for each defender", attackers = 3 },
	})("refuses $case", function(row: any)
		local obstacle = RaidRules.getObstacle(
			createGang(row.attacker),
			createGang(row.defender),
			row.attackers or 1,
			row.defenders or 1,
			NOW
		)

		expect(obstacle).toBeTruthy()
	end)
end)

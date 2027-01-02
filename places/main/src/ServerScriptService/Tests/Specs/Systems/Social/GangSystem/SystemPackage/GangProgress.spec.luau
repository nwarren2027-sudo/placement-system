--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const PACKAGE = "@game/ServerScriptService/Modules/Systems/Social/GangSystem/SystemPackage"
const GangProgress = require(
	"@game/ServerScriptService/Modules/Systems/Social/GangSystem/SystemPackage/GangProgress"
)
const GangRules =
	require("@game/ServerScriptService/Modules/Systems/Social/GangSystem/SystemPackage/GangRules")

const DAY = 86400
const NOW = 20000 * DAY

local function createGang(): GangRules.Gang
	return GangRules.create("G", "Bay Kings", "x", "Teal")
end

local function add(gang: GangRules.Gang, counts: GangProgress.Counts, now: number): GangRules.Gang
	return GangProgress.add(gang, counts, now) :: GangRules.Gang
end

describe("GangProgress", function()
	it("stops earning at the daily limit, and starts again the next day", function()
		local gang = add(createGang(), { Crate = 8 }, NOW)
		local full = add(gang, { Crate = 50 }, NOW + DAY - 1)
		local nextDay = add(full, { Crate = 1 }, NOW + DAY)

		expect(GangProgress.getReputation(gang)).toBe(80)
		expect(GangProgress.getReputation(full)).toBe(100)
		expect(GangProgress.getReputation(nextDay)).toBe(110)
		expect(GangProgress.getTotal(nextDay, "Crate")).toBe(59)
	end)

	it("pays an achievement once", function()
		local before = add(createGang(), { Job = 9 }, NOW)
		local after = add(before, { Job = 1 }, NOW)
		local later = add(after, { Job = 1 }, NOW)

		expect(GangProgress.getReputation(before)).toBe(45)
		expect(GangProgress.getReputation(after)).toBe(100)
		expect(GangProgress.getReputation(later)).toBe(105)
	end)

	it("raises the level exactly at its reputation", function()
		local gang = createGang()
		local levels = {}
		for _, reputation in { 0, 99, 100, 24999, 25000, 1e6 } do
			gang.Progress = { Reputation = reputation, Totals = {}, Day = 0, Today = {} }
			table.insert(levels, GangProgress.getLevel(gang))
		end

		expect(levels).toEqual({ 1, 1, 2, 9, 10, 10 })
	end)

	it("lets peaceful work earn more a day than going after other gangs", function()
		local peaceful, hostile = 0, 0
		for _, entry in GangProgress.Activities do
			local most = entry.Daily * entry.Reputation
			if entry.Id == "Capture" or entry.Id == "Guard" or entry.Id == "Crate" then
				hostile += most
			else
				peaceful += most
			end
		end

		expect(peaceful).toBeGreaterThan(2 * hostile)
	end)
end)

describe("GangProgressServerService", function()
	local service: any
	local saved: GangRules.Gang
	local hasAnswer: boolean

	beforeEach(function()
		jest.resetModules()
		service = (require :: any)(`{PACKAGE}/GangProgressServerService`)
		saved, hasAnswer = createGang(), true
		service:Configure({
			GetGang = function(player: any)
				return if player.IsMember then saved else nil
			end,
			ChangeAsync = function(_, change): (GangRules.Gang?, string?, boolean)
				if not hasAnswer then
					return nil, "Down", false
				end
				saved = change(saved) :: GangRules.Gang
				return saved, nil, true
			end,
			OnSaved = function() end,
		})
	end)

	it("counts members who work at the same time as together", function()
		local first, second = { UserId = 1, IsMember = true }, { UserId = 2, IsMember = true }

		service:AddWork(first, "Job")
		service:AddWork(first, "Job")
		service:AddWork(second, "Job")
		service:AddWork({ UserId = 3, IsMember = false }, "Job")
		service:SaveAsync()

		expect(GangProgress.getTotal(saved, "Job")).toBe(3)
		expect(GangProgress.getTotal(saved, "Together")).toBe(1)
	end)

	it("keeps what couldn't be saved for the next try", function()
		service:Add("G", "Rent", 2)
		hasAnswer = false
		service:SaveAsync()
		service:Add("G", "Rent", 1)
		hasAnswer = true

		service:SaveAsync()
		service:SaveAsync()

		expect(GangProgress.getTotal(saved, "Rent")).toBe(3)
	end)
end)

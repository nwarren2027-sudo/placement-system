--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const afterEach = JestGlobals.afterEach
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const ServerScriptService = game:GetService("ServerScriptService")
const PACKAGE = ServerScriptService.Modules.Systems.Gameplay.CosmeticSystem.SystemPackage

const SLOTS = { Cap = "Hat", Crown = "Hat", Tee = "Top" }

local CosmeticServerService: any
local player: any
local record: any
local cash: number
local isNear: boolean
local obstacle: string?

local function act(...: any)
	-- Past the request limit's window.
	jest.advanceTimersByTime(1100)
	CosmeticServerService:HandleRequest(player, ...)
end

describe("CosmeticServerService", function()
	beforeEach(function()
		jest.useFakeTimers()
		jest.resetModules()
		jest.mock(PACKAGE.CosmeticNetwork, function()
			local remote = { FireClient = function() end }
			return { Changed = remote, Opened = remote }
		end)
		jest.mock(ServerScriptService.Modules.Utilities.Reach, function()
			return {
				isNear = function()
					return isNear
				end,
			}
		end)
		player, cash, isNear, obstacle = {}, 100, true, nil
		record = { Owned = { Cap = true }, Equipped = {} }
		CosmeticServerService = require(PACKAGE.CosmeticServerService) :: any
		CosmeticServerService:Configure({
			GetRecord = function()
				return record
			end,
			GetSlot = function(id)
				return SLOTS[id]
			end,
			GetOffer = function()
				return {
					Goods = { Cap = { Price = 60 }, Crown = { Price = 60 }, Tee = { Price = 60 } },
				}
			end,
			Sell = function(_, _, _, give): (boolean, string?)
				if cash < 60 then
					return false, "Too poor"
				end
				cash -= 60
				give()
				return true, nil
			end,
			GetObstacle = function()
				return obstacle
			end,
			OnChanged = function() end,
			Notify = function() end,
			Save = function() end,
		})
		CosmeticServerService:Open(player, "Store", Vector3.zero)
	end)
	afterEach(function()
		jest.useRealTimers()
	end)

	it("sells each thing once and puts it on", function()
		act("Buy", "Crown", 60)
		act("Buy", "Crown", 60)
		act("Buy", "Cap", 60)

		expect(record.Owned.Crown).toBe(true)
		expect(record.Equipped).toEqual({ Hat = "Crown" })
		expect(cash).toBe(40)
	end)

	it.each({
		{ "from too far away", "Far" },
		{ "at an old price", "Price" },
		{ "without the money", "Poor" },
		{ "in custody", "Held" },
	})("sells nothing %s", function(_, case)
		isNear = case ~= "Far"
		cash = if case == "Poor" then 10 else 100
		obstacle = if case == "Held" then "No" else nil

		act("Buy", "Tee", if case == "Price" then 50 else 60)

		expect(record.Owned.Tee).toBeNil()
		expect(record.Equipped).toEqual({})
	end)

	it.each({
		{ "something not owned", { Top = "Tee" } },
		{ "something in the wrong slot", { Top = "Cap" } },
		{ "something unknown", { Hat = "Halo" } },
		{ "no look at all", "Cap" },
	} :: { { any } })("refuses to dress a player in %s", function(_, look)
		record.Equipped = { Hat = "Cap" }

		act("Wear", look)
		act("SaveOutfit", 1, look)

		expect(record.Equipped).toEqual({ Hat = "Cap" })
		expect(record.Outfits).toBeNil()
	end)

	it("keeps outfits to wear again, in a few places only", function()
		act("SaveOutfit", 1, { Hat = "Cap" })
		act("SaveOutfit", 5, { Hat = "Cap" })
		act("Wear", {})
		expect(record.Equipped).toEqual({})

		act("WearOutfit", 1)

		expect(record.Equipped).toEqual({ Hat = "Cap" })
		expect(record.Outfits).toEqual({ ["1"] = { Hat = "Cap" } })
	end)
end)

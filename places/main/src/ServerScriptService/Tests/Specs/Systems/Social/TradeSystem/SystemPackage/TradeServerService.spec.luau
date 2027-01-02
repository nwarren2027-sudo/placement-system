--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

local views = {} :: { [any]: any }

const PACKAGE = game.ServerScriptService.Modules.Systems.Social.TradeSystem.SystemPackage
jest.mock(PACKAGE.TradeNetwork, function()
	local remote = {
		FireClient = function(_, player, view)
			views[player] = view
		end,
	}
	return { Changed = remote, Asked = { FireClient = function() end }, Request = remote }
end)

const TradeServerService = require(
	"@game/ServerScriptService/Modules/Systems/Social/TradeSystem/SystemPackage/TradeServerService"
) :: any

local first: any, second: any
local exchanges = {} :: { any }

local function createPlayer(): any
	local character = Instance.new("Model")
	Instance.new("Humanoid").Parent = character
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Parent = character
	return { Character = character, DisplayName = "Tester" }
end

local function answerBoth(action: "Ready" | "Confirm")
	for _, player in { first, second } do
		if action == "Ready" then
			TradeServerService:SetReady(player, views[player].Version, true)
		else
			TradeServerService:Confirm(player, views[player].Version)
		end
	end
end

describe("TradeServerService", function()
	beforeEach(function()
		views, exchanges = {}, {}
		first, second = createPlayer(), createPlayer()
		TradeServerService:Configure({
			GetCash = function()
				return 100
			end,
			GetCount = function(_, id)
				return if id == "Apple" then 3 else 0
			end,
			Exchange = function(_, firstOffer, _, secondOffer)
				table.insert(exchanges, { firstOffer, secondOffer })
				return true, nil
			end,
			Notify = function() end,
		})
	end)

	local function start()
		TradeServerService:Ask(first, second)
		TradeServerService:Ask(second, first)
	end

	it("starts only once the other player answers, and only up close", function()
		TradeServerService:Ask(first, second)
		TradeServerService:Ask(first, second)
		local wasStarted = views[first] ~= nil
		second.Character.HumanoidRootPart.Position = Vector3.new(50, 0, 0)
		TradeServerService:Ask(second, first)
		local wasStartedFar = views[first] ~= nil
		second.Character.HumanoidRootPart.Position = Vector3.zero
		TradeServerService:Ask(second, first)

		expect(wasStarted).toBe(false)
		expect(wasStartedFar).toBe(false)
		expect(views[first] ~= nil and views[second] ~= nil).toBe(true)
	end)

	it("swaps exactly what both confirmed, once", function()
		start()
		-- The second to ask is the first side of the trade.
		TradeServerService:SetOffer(second, 0, { Apple = 2 })
		TradeServerService:SetOffer(first, 40, {})
		answerBoth("Ready")
		local version = views[first].Version
		answerBoth("Confirm")
		TradeServerService:Confirm(first, version)

		expect(exchanges).toEqual({
			{ { Cash = 0, Items = { Apple = 2 } }, { Cash = 40, Items = {} } } :: { any },
		})
		expect(views).toEqual({})
	end)

	it("needs both to agree again after an offer changes", function()
		start()
		TradeServerService:SetOffer(second, 0, { Apple = 2 })
		answerBoth("Ready")
		local version = views[first].Version
		TradeServerService:Confirm(first, version)
		TradeServerService:SetOffer(second, 0, {})
		TradeServerService:SetReady(first, version, true)
		TradeServerService:Confirm(first, version)
		TradeServerService:Confirm(second, views[second].Version)

		expect(exchanges).toEqual({})
		expect(views[first].Mine.IsReady).toBe(false)
		expect(views[second].Mine.IsReady).toBe(false)
	end)

	it("refuses offers of more than the player has, or of broken amounts", function()
		start()
		for _, cash in { -1, 0.5, 0 / 0, math.huge, 101, "5" } :: { any } do
			TradeServerService:SetOffer(first, cash, {})
		end
		for _, items in
			{ { Apple = 4 }, { Apple = -1 }, { Apple = 0.5 }, { Gold = 1 }, 5 } :: { any }
		do
			TradeServerService:SetOffer(first, 0, items)
		end

		expect(views[first].Mine.Offer).toEqual({ Cash = 0, Items = {} })
	end)

	it("ends when someone walks away", function()
		start()
		first.Character.HumanoidRootPart.Position = Vector3.new(50, 0, 0)

		TradeServerService:CheckDistances()

		expect(views).toEqual({})
	end)
end)

--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const PACKAGE = game.ServerScriptService.Modules.Systems.Economy.ShopSystem.SystemPackage
jest.mock(PACKAGE.ShopNetwork, function()
	local remote = { FireClient = function() end }
	return { Buy = remote, Opened = remote, Changed = remote }
end)

const ShopServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/ShopSystem/SystemPackage/ShopServerService"
) :: any

local player: any
local goods: any
local sold: { number }

describe("ShopServerService", function()
	beforeEach(function()
		local character = Instance.new("Model")
		Instance.new("Humanoid").Parent = character
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Parent = character
		player = { Character = character }
		goods = { Price = 5, Left = 4 }
		sold = {}
		ShopServerService:Configure({
			GetOffer = function(name)
				return if name == "Shop" then { Goods = { Cola = goods } } else nil
			end,
			Sell = function(_, _, _, _, amount)
				table.insert(sold, amount)
				return nil
			end,
			Notify = function() end,
		})
	end)

	it("sells what the player asks for at the price they saw", function()
		ShopServerService:Open(player, "Shop", Vector3.zero)

		ShopServerService:HandleBuy(player, "Cola", 3, 5)

		expect(sold).toEqual({ 3 })
	end)

	it("refuses a sale when the price or stock changed, or the player left", function()
		ShopServerService:HandleBuy(player, "Cola", 1, 5)
		ShopServerService:Open(player, "Shop", Vector3.zero)
		ShopServerService:HandleBuy(player, "Cola", 1, 4)
		ShopServerService:HandleBuy(player, "Cola", 5, 5)
		ShopServerService:Open(player, "Shop", Vector3.new(500, 0, 0))
		ShopServerService:HandleBuy(player, "Cola", 1, 5)

		expect(sold).toEqual({})
	end)

	it("ignores amounts and items that make no sense", function()
		goods.Left = nil
		ShopServerService:Open(player, "Shop", Vector3.zero)

		for _, amount in { 0, -1, 1.5, 0 / 0, 11, "1" } :: { any } do
			ShopServerService:HandleBuy(player, "Cola", amount, 5)
		end
		ShopServerService:HandleBuy(player, "Gold", 1, 5)

		expect(sold).toEqual({})
	end)
end)

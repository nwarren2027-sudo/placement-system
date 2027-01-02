--!strict
const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const HoursCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Economy/OpeningHoursSystem/Implementation/HoursCatalog"
)
const OpeningHours = require(
	"@game/ServerScriptService/Modules/Systems/Economy/OpeningHoursSystem/SystemPackage/OpeningHours"
)
const ShopCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Economy/ShopSystem/Implementation/ShopCatalog"
)

describe("HoursCatalog", function()
	it("leaves a store open at every hour that sells food and first aid", function()
		local hoursWithout = {}
		for clock = 0, 23 do
			local isServed = false
			for name, prices in ShopCatalog.Shops :: { [string]: { [string]: number? } } do
				local hours = HoursCatalog.Stores[name]
				local isOpen = not hours or OpeningHours.isOpen(hours, clock)
				if isOpen and prices.Burger and prices.FirstAidKit then
					isServed = true
				end
			end
			if not isServed then
				table.insert(hoursWithout, clock)
			end
		end

		expect(hoursWithout).toEqual({})
	end)
end)

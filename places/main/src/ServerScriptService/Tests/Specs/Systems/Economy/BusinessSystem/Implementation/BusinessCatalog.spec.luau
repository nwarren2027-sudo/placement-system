--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const BusinessCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Economy/BusinessSystem/Implementation/BusinessCatalog"
)

describe("BusinessCatalog", function()
	it("has no business that loses money or pays for itself within five hours", function()
		local offenders = {}
		for id, business in BusinessCatalog.Businesses :: { [string]: any } do
			local profit = business.Sales * (business.UnitPrice - business.UnitCost)
				- business.Upkeep
			if profit <= 0 or business.Price / profit < 5 * 60 then
				table.insert(offenders, id)
			end
		end

		expect(offenders).toEqual({})
	end)
end)

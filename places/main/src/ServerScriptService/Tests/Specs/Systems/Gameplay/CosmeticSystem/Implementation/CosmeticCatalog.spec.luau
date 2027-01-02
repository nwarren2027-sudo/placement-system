--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const CosmeticCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/CosmeticSystem/Implementation/CosmeticCatalog"
)

describe("CosmeticCatalog", function()
	it("sells everything somewhere, for a price, and has something to show", function()
		local wrong = {}
		for id, cosmetic in CosmeticCatalog.Cosmetics :: { [string]: CosmeticCatalog.Cosmetic } do
			local isSold = cosmetic.Store == CosmeticCatalog.BarberStore
				or table.find(CosmeticCatalog.ClothingStores, cosmetic.Store) ~= nil
			local hasLook = #cosmetic.Assets > 0 or cosmetic.Prop ~= nil
			if not isSold or cosmetic.Price <= 0 or not hasLook then
				table.insert(wrong, id)
			end
		end

		expect(wrong).toEqual({})
	end)
end)

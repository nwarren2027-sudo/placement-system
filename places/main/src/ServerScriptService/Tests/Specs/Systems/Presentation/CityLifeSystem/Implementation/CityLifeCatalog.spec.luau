--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const CityLifeCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/CityLifeSystem/Implementation/CityLifeCatalog"
)
const CosmeticCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/CosmeticSystem/Implementation/CosmeticCatalog"
)
const MapData = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/Implementation/MapData"
)

describe("CityLifeCatalog", function()
	it("only names things that exist", function()
		local missing = {}
		for name, look in CityLifeCatalog.Looks :: { [string]: any } do
			for slot, id in look.Wear do
				local cosmetic = CosmeticCatalog.Cosmetics[id]
				if not cosmetic or cosmetic.Slot ~= slot then
					table.insert(missing, `{name} wears {id}`)
				end
			end
		end
		for name, area in CityLifeCatalog.Areas :: { [string]: CityLifeCatalog.Area } do
			for _, look in area.Looks do
				if not CityLifeCatalog.Looks[look] then
					table.insert(missing, `{name} has {look}`)
				end
			end
			for _, vehicle in area.Vehicles do
				if not table.find(CityLifeCatalog.Vehicles, vehicle) then
					table.insert(missing, `{name} has {vehicle}`)
				end
			end
		end
		for _, district in MapData.Districts do
			if not CityLifeCatalog.Areas[district.Name] then
				table.insert(missing, district.Name)
			end
		end

		expect(missing).toEqual({})
	end)
end)

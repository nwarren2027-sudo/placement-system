--!strict

const HttpService = game:GetService("HttpService")

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it

const ProfileTemplate = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/Implementation/ProfileTemplate"
)

describe("ProfileTemplate", function()
	it("has a migration from every older version", function()
		local missing = {}
		for version = 1, ProfileTemplate.Template.Version - 1 do
			if not ProfileTemplate.Migrations[version] then
				table.insert(missing, version)
			end
		end

		expect(missing).toEqual({})
	end)

	it("holds only values a DataStore can keep", function()
		local encoded = HttpService:JSONEncode(ProfileTemplate.Template)

		expect(HttpService:JSONDecode(encoded)).toEqual(ProfileTemplate.Template)
	end)
end)

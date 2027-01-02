--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const NETWORK_PATH =
	game.ServerScriptService.Modules.Systems.Core.SettingsSystem.SystemPackage.SettingsNetwork
jest.mock(NETWORK_PATH, function()
	return { Request = {}, Loaded = {} }
end)

const SettingsServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/SettingsSystem/SystemPackage/SettingsServerService"
) :: any

describe("SettingsServerService", function()
	it("saves only options that exist", function()
		local player = {}
		local saved = {}
		SettingsServerService:Configure({
			Settings = { { Name = "Minimap", Options = { "On", "Off" } } },
			GetSaved = function()
				return saved
			end,
		})

		SettingsServerService:HandleRequest(player, "Minimap", "Off")
		SettingsServerService:HandleRequest(player, "Minimap", "Sideways")
		SettingsServerService:HandleRequest(player, "Minimap", { "On" })
		SettingsServerService:HandleRequest(player, "Cash", "On")
		SettingsServerService:HandleRequest(player, nil, nil)

		expect(saved).toEqual({ Minimap = "Off" })
	end)
end)

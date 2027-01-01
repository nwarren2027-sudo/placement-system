--!strict

const Players = game:GetService("Players")

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

-- What the fake DataStore holds, by key, and whether it answers.
local saved = {} :: { [string]: any }
local isServiceDown = false
local openProfile = nil :: any

local function copy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local result = {}
	for key, item in value do
		result[key] = copy(item)
	end
	return result
end

local function fillMissing(target: any, template: any)
	for key, value in template do
		if target[key] == nil then
			target[key] = copy(value)
		elseif typeof(value) == "table" then
			fillMissing(target[key], value)
		end
	end
end

local function createProfile(key: string, template: any): any
	local isActive = true
	local onEnd = {} :: { () -> () }
	local profile: any = { Data = copy(saved[key] or template) }
	profile.OnSessionEnd = {
		Connect = function(_, listener)
			table.insert(onEnd, listener)
		end,
	}
	function profile:IsActive()
		return isActive
	end
	function profile:Reconcile()
		fillMissing(self.Data, template)
	end
	function profile:AddUserId() end
	function profile:Save()
		saved[key] = copy(self.Data)
	end
	function profile:EndSession()
		self:Save()
		isActive = false
		for _, listener in onEnd do
			listener()
		end
	end
	return profile
end

const fakeProfileStore: any = {}

function fakeProfileStore.New(_: string, template: any): any
	local store = {}
	function store:StartSessionAsync(key: string): any
		if isServiceDown then
			return nil
		end
		openProfile = createProfile(key, template)
		return openProfile
	end
	return store
end

jest.mock("@game/ServerScriptService/ServerPackages/ProfileStore", function(): any
	return fakeProfileStore
end)

const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
) :: any

local function join(): any
	local player = { UserId = 7, Parent = Players :: any, KickedWith = nil :: string? }
	function player:Kick(message: string)
		self.KickedWith = message
		self.Parent = nil
	end
	function player:SetAttribute() end
	DataServerService:LoadAsync(player)
	return player
end

local function leave(player: any)
	player.Parent = nil
	DataServerService:Release(player)
end

describe("DataServerService", function()
	beforeEach(function()
		saved = {}
		isServiceDown = false
		DataServerService:Configure({
			StoreName = "Test",
			Template = { Version = 3, Money = { Cash = 10, Bank = 0 } },
			Migrations = {
				[1] = function(data: any)
					data.Money = { Cash = data.Coins }
					data.Coins = nil
				end,
				[2] = function(data: any)
					data.Money.Cash *= 100
				end,
			},
			KickMessages = {
				Unavailable = "unavailable",
				TooNew = "too new",
				BadMigration = "bad migration",
			},
			SessionEndedMessage = "ended",
		})
	end)

	it("gives back what a player changed after they leave and rejoin", function()
		local first = join()
		DataServerService:GetData(first).Money.Cash = 55
		leave(first)

		local second = join()

		expect(DataServerService:GetData(second).Money).toEqual({ Cash = 55, Bank = 0 })
	end)

	it("upgrades an old save one version at a time and fills in new fields", function()
		saved["7"] = { Coins = 4 }

		local player = join()

		expect(DataServerService:GetData(player)).toEqual({
			Version = 3,
			Money = { Cash = 400, Bank = 0 },
		})
	end)

	it.each({
		{ Case = "made by newer code", Save = { Version = 4 } :: any, Message = "too new" },
		{ Case = "an upgrade fails on", Save = { Version = 2 } :: any, Message = "bad migration" },
	})("turns away a player with a save $Case and leaves it alone", function(row)
		saved["7"] = copy(row.Save)

		local player = join()

		expect(player.KickedWith).toBe(row.Message)
		expect(DataServerService:GetData(player)).toBeNil()
		expect(saved["7"]).toEqual(row.Save)
	end)

	it("turns away a player whose save can't be reached", function()
		isServiceDown = true

		local player = join()

		expect(player.KickedWith).toBe("unavailable")
		expect(DataServerService:GetData(player)).toBeNil()
	end)

	it("stops giving out data once another server takes the save", function()
		local player = join()

		openProfile:EndSession()

		expect(DataServerService:GetData(player)).toBeNil()
		expect(player.KickedWith).toBe("ended")
	end)
end)

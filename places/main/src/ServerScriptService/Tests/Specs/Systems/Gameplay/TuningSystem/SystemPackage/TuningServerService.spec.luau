--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const NETWORK_PATH =
	game.ServerScriptService.Modules.Systems.Gameplay.TuningSystem.SystemPackage.TuningNetwork
jest.mock(NETWORK_PATH, function()
	return { Opened = { FireClient = function() end }, Request = {} }
end)

const TuningCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/TuningSystem/Implementation/TuningCatalog"
)
const TuningServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/TuningSystem/SystemPackage/TuningServerService"
) :: any

const FAR = Vector3.new(500, 0, 0)

local cars = {} :: { [any]: any }
local money = 0

local function createPlayer(car: any?): any
	local character = Instance.new("Model")
	Instance.new("Humanoid").Parent = character
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = Vector3.zero
	root.Parent = character
	local player = { Character = character }
	if car then
		local model = Instance.new("Model")
		local chassis = Instance.new("Part")
		chassis.Position = Vector3.zero
		chassis.Parent = model
		model.PrimaryPart = chassis
		cars[player] = { Record = car, Model = model }
	end
	return player
end

describe("TuningServerService", function()
	beforeEach(function()
		cars, money = {}, 100000
		TuningServerService:Configure({
			GetCarOut = function(player): (any, Model?)
				local car = cars[player]
				if not car then
					return nil, nil
				end
				return car.Record, car.Model
			end,
			GetPlayersWithCarOut = function()
				local players = {}
				for player in cars do
					table.insert(players, player)
				end
				return players
			end,
			GetOffer = TuningCatalog.getOffer,
			Purchase = function(_, price, _, deliver): (boolean, string?)
				if money < price or not deliver() then
					return false, "No"
				end
				money -= price
				return true, nil
			end,
			Rebuild = function() end,
			Notify = function() end,
		})
	end)

	it("sells a look once and swaps it for another", function()
		local car = { Model = "Sports" } :: any
		local player = createPlayer(car)
		TuningServerService:Open(player, Vector3.zero)

		expect((TuningServerService:Buy(player, "Paint", "Red"))).toBe(true)
		local afterRed = money
		expect((TuningServerService:Buy(player, "Paint", "Red"))).toBe(false)
		expect(money).toBe(afterRed)
		expect((TuningServerService:Buy(player, "Paint", "Blue"))).toBe(true)
		expect(car.Paint).toBe("Blue")
		expect((TuningServerService:Buy(player, "Paint", "Stock"))).toBe(true)
		expect(car.Paint).toBeNil()
		expect(money).toBeLessThan(afterRed)
	end)

	it("sells upgrades one level at a time up to the last", function()
		local car = { Model = "Compact" } :: any
		local player = createPlayer(car)
		TuningServerService:Open(player, Vector3.zero)

		expect((TuningServerService:Buy(player, "Engine", "2"))).toBe(false)
		for _, level in { "1", "2", "3" } do
			expect((TuningServerService:Buy(player, "Engine", level))).toBe(true)
		end
		expect((TuningServerService:Buy(player, "Engine", "4"))).toBe(false)
		expect(car.Engine).toBe(3)
	end)

	it("repairs a worn car and charges nothing for a new one", function()
		local car = { Model = "Compact", Condition = 40.5 } :: any
		local player = createPlayer(car)
		TuningServerService:Open(player, Vector3.zero)

		expect((TuningServerService:Buy(player, "Repair", ""))).toBe(true)
		expect(car.Condition).toBeNil()
		local left = money
		expect(left).toBeLessThan(100000)
		expect((TuningServerService:Buy(player, "Repair", ""))).toBe(false)
		expect(money).toBe(left)
	end)

	it("changes nothing when the player can't have the work", function()
		local car = { Model = "Compact" } :: any
		local player = createPlayer(car)
		TuningServerService:Buy(player, "Glow", "Blue")
		TuningServerService:Open(player, FAR)
		TuningServerService:Buy(player, "Glow", "Blue")
		TuningServerService:Open(player, Vector3.zero)
		TuningServerService:Buy(player, "Paint", "Red")
		TuningServerService:Buy(player, "Glow", "Sparkle")
		TuningServerService:Buy(player, "Model", "Sports")
		cars[player].Model:PivotTo(CFrame.new(FAR))
		TuningServerService:Buy(player, "Glow", "Blue")
		cars[player].Model:PivotTo(CFrame.identity)
		for _, value in { 5, {}, true } :: { any } do
			TuningServerService:HandleRequest(player, "Glow", value)
			TuningServerService:HandleRequest(player, value, "Blue")
		end
		money = 5
		TuningServerService:Buy(player, "Glow", "Blue")

		expect(money).toBe(5)
		expect(car).toEqual({ Model = "Compact" })
	end)

	it("works only on a car that is out", function()
		local player = createPlayer()

		expect(TuningServerService:Open(player, Vector3.zero)).toBeTruthy()
		expect((TuningServerService:Buy(player, "Glow", "Blue"))).toBe(false)
	end)

	it("damages a car that stops dead and leaves it alone once it is parked", function()
		local car = { Model = "Compact" } :: any
		local player = createPlayer(car)
		local chassis = cars[player].Model.PrimaryPart
		chassis.AssemblyLinearVelocity = Vector3.zAxis * 120
		TuningServerService:UpdateWear(0)
		chassis.AssemblyLinearVelocity = Vector3.zero

		TuningServerService:UpdateWear(0.03)
		local condition = car.Condition
		TuningServerService:UpdateWear(60)

		expect(condition).toBeLessThan(95)
		expect(car.Condition).toBe(condition)
	end)
end)

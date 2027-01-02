--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const NETWORK_PATH =
	game.ServerScriptService.Modules.Systems.Gameplay.GarageSystem.SystemPackage.GarageNetwork
jest.mock(NETWORK_PATH, function()
	local remote = { FireClient = function() end }
	return { Changed = remote, Located = remote, Opened = remote, Request = remote }
end)

const GarageServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/GarageSystem/SystemPackage/GarageServerService"
) :: any

const DEALER = { Name = "Test Motors", Prices = { Sedan = 100, Sports = 900 } }
const FAR = Vector3.new(500, 0, 0)

local saves = {} :: { [any]: any }
local street = {} :: { [Instance]: boolean? }
local hasSpace = true
local nextUserId = 0

local function createPlayer(money: number): any
	local character = Instance.new("Model")
	Instance.new("Humanoid").Parent = character
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = Vector3.zero
	root.Parent = character
	nextUserId += 1
	local player = { Character = character, UserId = nextUserId }
	saves[player] = { Money = money, Owned = {} }
	return player
end

local function giveCar(player: any, modelId: string): string
	local carId = `{player.UserId}-{modelId}`
	saves[player].Owned[carId] = { Model = modelId }
	return carId
end

local function countOwned(player: any): number
	local count = 0
	for _ in saves[player].Owned do
		count += 1
	end
	return count
end

local function getStreet(): { any }
	local models = {}
	for model in street do
		table.insert(models, model)
	end
	return models
end

local function bringOut(player: any, modelId: string): (any, string)
	local carId = giveCar(player, modelId)
	GarageServerService:OpenGarage(player, "Garage", Vector3.zero)
	GarageServerService:Retrieve(player, carId)
	return getStreet()[1], carId
end

describe("GarageServerService", function()
	beforeEach(function()
		saves, street, hasSpace = {}, {}, true
		GarageServerService:Configure({
			GetOwned = function(player)
				return saves[player] and saves[player].Owned
			end,
			Purchase = function(player, _, price, _, deliver): (boolean, string?)
				if saves[player].Money < price or not deliver() then
					return false, "No"
				end
				saves[player].Money -= price
				return true, nil
			end,
			GetName = function(modelId)
				return modelId
			end,
			FindSpot = function(): CFrame?
				return if hasSpace then CFrame.identity else nil
			end,
			GetHome = function()
				return "Garage"
			end,
			Spawn = function(_, car, frame): Model?
				local model = Instance.new("Model")
				model.Name = car.Model
				model.WorldPivot = frame
				model:SetAttribute("Paint", car.Paint)
				street[model] = true
				return model
			end,
			Remove = function(model)
				street[model] = nil
			end,
			IsLost = function(model)
				return model:GetAttribute("IsSunk") == true
			end,
			Notify = function() end,
		})
	end)

	it("sells a car the player can afford and parks it outside", function()
		local player = createPlayer(150)
		GarageServerService:OpenDealer(player, DEALER, Vector3.zero)

		expect((GarageServerService:Buy(player, "Sedan"))).toBe(true)

		expect(saves[player].Money).toBe(50)
		expect(countOwned(player)).toBe(1)
		expect(getStreet()[1].Name).toBe("Sedan")
	end)

	it("keeps a bought car in the garage when there is no room outside", function()
		local player = createPlayer(150)
		GarageServerService:OpenDealer(player, DEALER, Vector3.zero)
		hasSpace = false

		expect((GarageServerService:Buy(player, "Sedan"))).toBe(true)

		expect(countOwned(player)).toBe(1)
		expect(#getStreet()).toBe(0)
	end)

	it("sells nothing the dealer doesn't offer, from afar, or that costs too much", function()
		local player = createPlayer(150)

		GarageServerService:Buy(player, "Sedan")
		GarageServerService:OpenGarage(player, "Garage", Vector3.zero)
		GarageServerService:Buy(player, "Sedan")
		GarageServerService:OpenDealer(player, DEALER, FAR)
		GarageServerService:Buy(player, "Sedan")
		GarageServerService:OpenDealer(player, DEALER, Vector3.zero)
		GarageServerService:Buy(player, "Sports")
		GarageServerService:Buy(player, "Rocket")

		expect(saves[player].Money).toBe(150)
		expect(countOwned(player)).toBe(0)
	end)

	it("keeps one car out at a time", function()
		local player = createPlayer(0)
		bringOut(player, "Sedan")
		local second = giveCar(player, "Sports")

		expect((GarageServerService:Retrieve(player, second))).toBe(true)

		expect(#getStreet()).toBe(1)
		expect(getStreet()[1].Name).toBe("Sports")
	end)

	it("leaves the car that is out where it is when there is no room for another", function()
		local player = createPlayer(0)
		local car = bringOut(player, "Sedan")
		local second = giveCar(player, "Sports")
		hasSpace = false

		expect((GarageServerService:Retrieve(player, second))).toBe(false)

		expect(getStreet()).toEqual({ car })
	end)

	it("brings out only the player's own cars, and only at a garage", function()
		local owner, thief = createPlayer(0), createPlayer(0)
		local carId = giveCar(owner, "Sedan")

		GarageServerService:OpenGarage(thief, "Garage", Vector3.zero)
		GarageServerService:Retrieve(thief, carId)
		GarageServerService:Retrieve(owner, carId)
		GarageServerService:OpenGarage(owner, "Garage", FAR)
		GarageServerService:Retrieve(owner, carId)

		expect(getStreet()).toEqual({})
	end)

	it("puts a car away without losing it", function()
		local player = createPlayer(0)
		local _, carId = bringOut(player, "Sedan")

		expect((GarageServerService:Store(player))).toBe(true)
		expect(getStreet()).toEqual({})
		expect((GarageServerService:Retrieve(player, carId))).toBe(true)
		expect(#getStreet()).toBe(1)
	end)

	it("lets others ride only once the owner unlocks, and never drive", function()
		local owner, other = createPlayer(0), createPlayer(0)
		local car = bringOut(owner, "Sedan")

		expect(GarageServerService:GetRole(owner, car)).toBe("Driver")
		expect(GarageServerService:GetRole(other, car)).toBeNil()
		GarageServerService:ToggleLock(other)
		expect(GarageServerService:GetRole(other, car)).toBeNil()
		GarageServerService:ToggleLock(owner)
		expect(GarageServerService:GetRole(other, car)).toBe("Passenger")
	end)

	it("shows a changed car where it stood, still unlocked", function()
		local player = createPlayer(0)
		local old, carId = bringOut(player, "Sedan")
		old:PivotTo(CFrame.new(40, 0, 8))
		GarageServerService:ToggleLock(player)
		saves[player].Owned[carId].Paint = "Red"

		GarageServerService:Rebuild(player)

		local models = getStreet()
		expect(#models).toBe(1)
		expect(models[1]:GetAttribute("Paint")).toBe("Red")
		expect(models[1]:GetPivot().Position).toBe(Vector3.new(40, 0, 8))
		expect(models[1]:GetAttribute("IsLocked")).toBe(false)
	end)

	it("returns a sunken car to the garage", function()
		local player = createPlayer(0)
		local car = bringOut(player, "Sedan")
		car:SetAttribute("IsSunk", true)

		GarageServerService:RecoverLost()

		expect(getStreet()).toEqual({})
		expect(countOwned(player)).toBe(1)
	end)

	it("ignores malformed requests", function()
		local player = createPlayer(1000)
		GarageServerService:OpenDealer(player, DEALER, Vector3.zero)

		for _, target in { 5, {}, true } :: { any } do
			GarageServerService:HandleRequest(player, "Buy", target)
			GarageServerService:HandleRequest(player, target, "Sedan")
		end

		expect(countOwned(player)).toBe(0)
	end)
end)

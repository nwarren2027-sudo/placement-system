--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const NETWORK_PATH =
	game.ServerScriptService.Modules.Systems.Gameplay.PropertySystem.SystemPackage.PropertyNetwork
jest.mock(NETWORK_PATH, function()
	local remote = { FireClient = function() end }
	return { Changed = remote, Opened = remote, Request = remote }
end)

const PropertyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PropertySystem/SystemPackage/PropertyServerService"
) :: any

const INSIDE = CFrame.new(0, 5000, 0)
const FAR = Vector3.new(500, 0, 0)

local saves = {} :: { [any]: any }
local built = {} :: { [Instance]: boolean? }
local nextUserId = 0

local function createPlayer(money: number): any
	local character = Instance.new("Model")
	Instance.new("Humanoid").Parent = character
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Parent = character
	character.PrimaryPart = root
	nextUserId += 1
	local player = {
		Character = character,
		UserId = nextUserId,
		Name = `Player{nextUserId}`,
		DisplayName = `Player{nextUserId}`,
	}
	saves[player] = { Money = money, Owned = {} }
	PropertyServerService:Refresh(player)
	return player
end

local function createOwner(): any
	local player = createPlayer(0)
	saves[player].Owned.Cottage = { AcquiredAt = 1 }
	return player
end

local function isInside(player: any): boolean
	return player.Character:GetPivot().Position.Y > 1000
end

local function enter(player: any, owner: any): boolean
	PropertyServerService:OpenDoor(player, "Cottage", Vector3.zero)
	PropertyServerService:Enter(player, "Cottage", owner.UserId)
	return isInside(player)
end

local function countBuilt(): number
	local count = 0
	for _ in built do
		count += 1
	end
	return count
end

describe("PropertyServerService", function()
	beforeEach(function()
		saves, built = {}, {}
		PropertyServerService:Configure({
			Properties = {
				Cottage = { Name = "Cottage", Price = 100 },
				Villa = { Name = "Villa", Price = 900 },
			},
			SaleShare = 0.5,
			GetOwned = function(player)
				return saves[player] and saves[player].Owned
			end,
			Purchase = function(player, property, deliver): (boolean, string?)
				if saves[player].Money < property.Price or not deliver() then
					return false, "No"
				end
				saves[player].Money -= property.Price
				return true, nil
			end,
			Refund = function(player, _, amount)
				saves[player].Money += amount
				return true
			end,
			CreateHome = function(): (Model?, CFrame?)
				local model = Instance.new("Model")
				built[model] = true
				return model, INSIDE
			end,
			RemoveHome = function(model)
				built[model] = nil
			end,
			MoveAsync = function(player, frame)
				player.Character:PivotTo(frame)
			end,
			Notify = function() end,
			OnStayChanged = function() end,
			OnSold = function() end,
			OnChanged = function() end,
		})
	end)

	it("sells a home once, at its door, to a player who can pay", function()
		local player = createPlayer(250)

		PropertyServerService:Buy(player, "Cottage")
		PropertyServerService:OpenDoor(player, "Cottage", FAR)
		PropertyServerService:Buy(player, "Cottage")
		PropertyServerService:OpenDoor(player, "Villa", Vector3.zero)
		PropertyServerService:Buy(player, "Cottage")
		PropertyServerService:Buy(player, "Villa")
		expect(saves[player].Money).toBe(250)
		expect(saves[player].Owned).toEqual({})

		PropertyServerService:OpenDoor(player, "Cottage", Vector3.zero)
		PropertyServerService:Buy(player, "Cottage")
		PropertyServerService:Buy(player, "Cottage")

		expect(saves[player].Money).toBe(150)
		expect(saves[player].Owned.Cottage).never.toBeNil()
	end)

	it("buys a home back for part of its price, once", function()
		local player = createOwner()
		PropertyServerService:OpenDoor(player, "Cottage", Vector3.zero)

		PropertyServerService:Sell(player, "Cottage")
		PropertyServerService:Sell(player, "Cottage")

		expect(saves[player].Money).toBe(50)
		expect(saves[player].Owned.Cottage).toBeNil()
	end)

	it("lets the owner in, and back out to where they came from", function()
		local owner = createOwner()

		expect(enter(owner, owner)).toBe(true)
		PropertyServerService:Leave(owner)

		expect(isInside(owner)).toBe(false)
		expect(countBuilt()).toBe(0)
	end)

	it("keeps others out of a locked home unless they have a key", function()
		local owner, guest, stranger = createOwner(), createPlayer(0), createPlayer(0)
		PropertyServerService:GiveKey(owner, "Cottage", guest.UserId)

		expect(enter(guest, owner)).toBe(true)
		expect(enter(stranger, owner)).toBe(false)
	end)

	it("lets anyone in once the home is unlocked", function()
		local owner, stranger = createOwner(), createPlayer(0)

		PropertyServerService:SetOpen(owner, "Cottage", true)

		expect(enter(stranger, owner)).toBe(true)
	end)

	it("sends out guests who may no longer stay, and nobody else", function()
		local owner, keyed, stranger = createOwner(), createPlayer(0), createPlayer(0)
		PropertyServerService:SetOpen(owner, "Cottage", true)
		PropertyServerService:GiveKey(owner, "Cottage", keyed.UserId)
		enter(owner, owner)
		enter(keyed, owner)
		enter(stranger, owner)

		PropertyServerService:SetOpen(owner, "Cottage", false)
		expect(isInside(stranger)).toBe(false)
		expect(isInside(keyed)).toBe(true)
		PropertyServerService:TakeKey(owner, "Cottage", keyed.UserId)

		expect(isInside(keyed)).toBe(false)
		expect(isInside(owner)).toBe(true)
	end)

	it("gives each owner of an address a home of their own", function()
		local first, second = createOwner(), createOwner()

		enter(first, first)
		enter(second, second)

		expect(countBuilt()).toBe(2)
	end)

	it("lets only the owner change who may come in", function()
		local owner, guest = createOwner(), createPlayer(0)

		PropertyServerService:SetOpen(guest, "Cottage", true)
		PropertyServerService:GiveKey(guest, "Cottage", guest.UserId)

		expect(enter(guest, owner)).toBe(false)
	end)

	it("closes a home when its owner leaves the game", function()
		local owner, guest = createOwner(), createPlayer(0)
		PropertyServerService:SetOpen(owner, "Cottage", true)
		enter(guest, owner)

		PropertyServerService:Release(owner)

		expect(isInside(guest)).toBe(false)
		expect(countBuilt()).toBe(0)
	end)
end)

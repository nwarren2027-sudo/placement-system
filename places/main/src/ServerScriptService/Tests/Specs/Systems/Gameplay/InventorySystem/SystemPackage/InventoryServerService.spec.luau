--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const NETWORK_PATH =
	game.ServerScriptService.Modules.Systems.Gameplay.InventorySystem.SystemPackage.InventoryNetwork
jest.mock(NETWORK_PATH, function()
	local remote = { FireClient = function() end }
	return { Changed = remote, StorageOpened = remote, Request = remote }
end)

const InventoryServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/SystemPackage/InventoryServerService"
) :: any

local inventories = {} :: { [any]: any }

local function createPlayer(items: { [string]: number }, distance: number?): any
	local character = Instance.new("Model")
	Instance.new("Humanoid").Parent = character
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = Vector3.new(distance or 0, 0, 0)
	root.Parent = character
	local player = { Character = character, DisplayName = "Tester" }
	inventories[player] = { Items = items, Equipped = {}, Storage = {} }
	return player
end

describe("InventoryServerService", function()
	local canSpawnDrop = true

	beforeEach(function()
		inventories = {}
		canSpawnDrop = true
		InventoryServerService:Configure({
			Limits = {
				Items = {
					Apple = { Name = "Apple", MaxStack = 5 },
					Paint = { Name = "Paint", MaxStack = 5, IsContraband = true },
					Bat = { Name = "Bat", MaxStack = 9, EquipSlot = "Hands", IsGear = true },
					Sack = { Name = "Sack", MaxStack = 1, EquipSlot = "Back", ExtraSlots = 2 },
				},
				BagSlots = 2,
				StorageSlots = 1,
				Gear = 2,
			},
			GetExtraStorage = function(player)
				return if player.HasHome then 1 else 0
			end,
			GetInventory = function(player)
				return inventories[player]
			end,
			Notify = function() end,
			SpawnDrop = function()
				return canSpawnDrop
			end,
			OnExchanged = function() end,
		})
	end)

	it("adds items until the bag is full, and then adds none of them", function()
		local player = createPlayer({})

		expect(InventoryServerService:Add(player, "Apple", 10)).toBe(true)
		expect((InventoryServerService:Add(player, "Apple", 1))).toBe(false)
		expect(inventories[player].Items).toEqual({ Apple = 10 })
	end)

	it("rejects amounts and items that could make or break counts", function()
		local player = createPlayer({ Apple = 3 })
		local accepted = {}

		for _, amount in { 0, -1, 0.5, 0 / 0, math.huge } do
			if InventoryServerService:Remove(player, "Apple", amount) then
				table.insert(accepted, amount)
			end
		end

		expect(accepted).toEqual({})
		expect((InventoryServerService:Add(player, "Gold", 1))).toBe(false)
		expect((InventoryServerService:Remove(player, "Apple", 4))).toBe(false)
		expect(inventories[player].Items).toEqual({ Apple = 3 })
	end)

	it("moves given items without changing the total", function()
		local giver, taker = createPlayer({ Apple = 4 }), createPlayer({ Apple = 1 })

		expect(InventoryServerService:Transfer(giver, taker, "Apple", 3)).toBe(true)
		expect(inventories[giver].Items).toEqual({ Apple = 1 })
		expect(inventories[taker].Items).toEqual({ Apple = 4 })
	end)

	it("changes neither player when a gift can't happen", function()
		local giver = createPlayer({ Apple = 4 })
		local full, far = createPlayer({ Apple = 10 }), createPlayer({}, 100)

		expect((InventoryServerService:Transfer(giver, full, "Apple", 1))).toBe(false)
		expect((InventoryServerService:Transfer(giver, far, "Apple", 1))).toBe(false)
		expect((InventoryServerService:Transfer(giver, giver, "Apple", 1))).toBe(false)
		expect(inventories[giver].Items).toEqual({ Apple = 4 })
		expect(inventories[full].Items).toEqual({ Apple = 10 })
		expect(inventories[far].Items).toEqual({})
	end)

	it("stores and takes items only near an opened storage, within its limit", function()
		local player = createPlayer({ Apple = 7 })

		expect((InventoryServerService:Store(player, "Apple", 1))).toBe(false)

		InventoryServerService:OpenStorage(player, Vector3.zero)
		expect(InventoryServerService:Store(player, "Apple", 5)).toBe(true)
		expect((InventoryServerService:Store(player, "Apple", 1))).toBe(false)
		expect(InventoryServerService:Take(player, "Apple", 2)).toBe(true)
		expect(inventories[player].Items).toEqual({ Apple = 4 })
		expect(inventories[player].Storage).toEqual({ Apple = 3 })
	end)

	it("stores more for a player with extra room", function()
		local player = createPlayer({ Apple = 10 })
		player.HasHome = true
		InventoryServerService:OpenStorage(player, Vector3.zero)

		expect((InventoryServerService:Store(player, "Apple", 10))).toBe(true)
	end)

	it("keeps a worn bag on while its extra slots are needed", function()
		local player = createPlayer({ Sack = 1 })

		InventoryServerService:SetEquipped(player, "Sack", true)
		expect(InventoryServerService:Add(player, "Apple", 10)).toBe(true)
		expect((InventoryServerService:SetEquipped(player, "Sack", false))).toBe(false)

		InventoryServerService:Remove(player, "Apple", 10)
		expect(InventoryServerService:Remove(player, "Sack", 1)).toBe(true)
		expect(inventories[player].Equipped).toEqual({})
	end)

	it("keeps an item that can't be dropped", function()
		local player = createPlayer({ Apple = 2 })
		canSpawnDrop = false

		expect((InventoryServerService:Drop(player, "Apple", 1))).toBe(false)
		expect(inventories[player].Items).toEqual({ Apple = 2 })
	end)

	it("handles several requests that arrive together", function()
		local player = createPlayer({ Apple = 1, Sack = 1 })

		InventoryServerService:HandleRequest(player, "Drop", "Apple", 1)
		InventoryServerService:HandleRequest(player, "Equip", "Sack", 1)

		expect(inventories[player].Items).toEqual({ Sack = 1 })
		expect(inventories[player].Equipped).toEqual({ Back = "Sack" })
	end)

	it("gives a client no way to add items", function()
		local requests: { { any } } = {
			{ "Add", "Apple", 1 },
			{ "Take", "Apple", 1 },
			{ "Drop", "Apple", -1 },
			{ "Drop", {}, "1" },
			{ "Give", "Apple", -1, "someone" },
		}
		local changed = {}

		for _, request in requests do
			local player = createPlayer({ Apple = 1 })
			InventoryServerService:HandleRequest(player, table.unpack(request))
			if inventories[player].Items.Apple ~= 1 then
				table.insert(changed, request)
			end
		end

		expect(changed).toEqual({})
	end)

	it("swaps items between full bags", function()
		local first, second = createPlayer({ Apple = 10 }), createPlayer({ Sack = 2 })

		expect(InventoryServerService:Exchange(first, { Apple = 10 }, second, { Sack = 2 })).toBe(
			true
		)
		expect(inventories[first].Items).toEqual({ Sack = 2 })
		expect(inventories[second].Items).toEqual({ Apple = 10 })
	end)

	it("changes neither bag when a swap can't happen", function()
		local first, second = createPlayer({ Apple = 4 }), createPlayer({ Sack = 2 })

		expect((InventoryServerService:Exchange(first, { Apple = 1 }, second, {}))).toBe(false)
		expect((InventoryServerService:Exchange(first, { Apple = 5 }, second, { Sack = 1 }))).toBe(
			false
		)
		expect(inventories[first].Items).toEqual({ Apple = 4 })
		expect(inventories[second].Items).toEqual({ Sack = 2 })
	end)

	it("limits how much gear is carried, however it comes", function()
		local player, friend = createPlayer({ Bat = 2 }), createPlayer({ Bat = 1, Apple = 1 }, 5)
		inventories[player].Storage = { Bat = 1 }
		InventoryServerService:OpenStorage(player, Vector3.zero)

		local accepted = {}
		for name, wasAccepted in
			{
				Add = InventoryServerService:Add(player, "Bat", 1),
				Take = InventoryServerService:Take(player, "Bat", 1),
				Gift = InventoryServerService:Transfer(friend, player, "Bat", 1),
				Swap = InventoryServerService:Exchange(player, {}, friend, { Bat = 1 }),
			}
		do
			if wasAccepted then
				table.insert(accepted, name)
			end
		end

		expect(accepted).toEqual({})
		expect(inventories[player].Items).toEqual({ Bat = 2 })
		expect((InventoryServerService:Transfer(player, friend, "Bat", 1))).toBe(true)
	end)

	it("keeps contraband out of storage", function()
		local player = createPlayer({ Paint = 2 })
		InventoryServerService:OpenStorage(player, Vector3.zero)

		expect((InventoryServerService:Store(player, "Paint", 1))).toBe(false)
		expect(inventories[player].Items).toEqual({ Paint = 2 })
	end)
end)

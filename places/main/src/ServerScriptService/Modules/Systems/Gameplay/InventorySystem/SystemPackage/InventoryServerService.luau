--!strict

const Players = game:GetService("Players")

const InventoryNetwork = require("./InventoryNetwork")
const InventoryRules = require("./InventoryRules")
const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")

type Inventory = InventoryRules.Inventory
export type Config = {
	Limits: InventoryRules.Limits,
	-- Storage slots this player has beyond the limit, if any can be gained.
	GetExtraStorage: ((player: Player) -> number)?,
	-- The player's saved inventory, or nil while it can't be changed.
	GetInventory: (player: Player) -> Inventory?,
	-- Whether the player may put things on or hold them now, and why not.
	CanEquip: ((player: Player) -> (boolean, string?))?,
	Notify: (player: Player, message: string) -> (),
	-- Puts a dropped item in the world. Returns false when it can't, and the item is kept.
	SpawnDrop: (player: Player, id: string, amount: number) -> boolean,
	-- Called after items move between a player and the world or another player.
	OnExchanged: (player: Player) -> (),
}

const MAX_AMOUNT = 1000
const GIVE_DISTANCE = 12
const STORAGE_DISTANCE = 16

local Module = {}

local config = nil :: Config?
local openStorages = {} :: { [Player]: Vector3? }
local limiter = RateLimiter.new(15)
local equipmentListeners = {} :: { (player: Player, equipped: { [string]: string? }) -> () }

local function getConfig(): Config
	if not config then
		error("InventoryServerService:Configure must be called first")
	end
	return config
end

local function getLimits(player: Player): InventoryRules.Limits
	local settings = getConfig()
	local limits = table.clone(settings.Limits)
	limits.StorageSlots += if settings.GetExtraStorage then settings.GetExtraStorage(player) else 0
	return limits
end

-- Every change goes through here. Rejects fractions, NaN, and amounts below one.
local function isAmount(amount: number): boolean
	return amount >= 1 and amount <= MAX_AMOUNT and amount % 1 == 0
end

local function commit(player: Player, inventory: Inventory, after: Inventory)
	local wasEquipped = inventory.Equipped
	inventory.Items = after.Items
	inventory.Equipped = after.Equipped
	inventory.Storage = after.Storage
	InventoryNetwork.Changed:FireClient(player, after)
	local isSame = true
	for _, equipped in { wasEquipped, after.Equipped } do
		for slot in equipped do
			isSame = isSame and wasEquipped[slot] == after.Equipped[slot]
		end
	end
	if not isSame then
		for _, listener in equipmentListeners do
			listener(player, after.Equipped)
		end
	end
end

local function change(
	player: Player,
	id: string,
	amount: number,
	bagSign: number,
	storageSign: number
): (boolean, string?)
	local settings = getConfig()
	local inventory = settings.GetInventory(player)
	if not inventory or not isAmount(amount) then
		return false, nil
	end
	local after, problem = InventoryRules.plan(
		inventory,
		getLimits(player),
		id,
		bagSign * amount,
		storageSign * amount
	)
	if not after then
		return false, problem
	end
	commit(player, inventory, after)
	return true, nil
end

--[[
	Sets the items, their limits, and where inventories are kept. Call it once,
	from a setup's Init.
]]
function Module:Configure(newConfig: Config)
	config = newConfig
end

--[[
	Adds items to the player's bag, all of them or none. Returns false and the
	reason when they don't fit. This is the only way items are made, and no client
	request reaches it.
]]
function Module:Add(player: Player, id: string, amount: number): (boolean, string?)
	return change(player, id, amount, 1, 0)
end

function Module:Remove(player: Player, id: string, amount: number): (boolean, string?)
	return change(player, id, amount, -1, 0)
end

-- How many the player carries. Storage is not counted.
function Module:GetCount(player: Player, id: string): number
	local inventory = getConfig().GetInventory(player)
	return inventory and inventory.Items[id] or 0
end

function Module:SetEquipped(player: Player, id: string, isEquipped: boolean): (boolean, string?)
	local settings = getConfig()
	local inventory = settings.GetInventory(player)
	if not inventory then
		return false, nil
	end
	local after, problem = InventoryRules.planEquip(inventory, settings.Limits, id, isEquipped)
	if not after then
		return false, problem
	end
	commit(player, inventory, after)
	return true, nil
end

--[[
	Lets the player use their storage while they stay near this position, and opens
	it on their screen.
]]
function Module:OpenStorage(player: Player, position: Vector3)
	openStorages[player] = position
	InventoryNetwork.StorageOpened:FireClient(player, position, STORAGE_DISTANCE)
end

function Module:Store(player: Player, id: string, amount: number): (boolean, string?)
	if not Reach.isNear(player, openStorages[player], STORAGE_DISTANCE) then
		return false, "You're too far from your storage."
	end
	local item = getConfig().Limits.Items[id]
	if item and item.IsContraband then
		return false, "That's too risky to leave in storage."
	end
	return change(player, id, amount, -1, 1)
end

function Module:Take(player: Player, id: string, amount: number): (boolean, string?)
	if not Reach.isNear(player, openStorages[player], STORAGE_DISTANCE) then
		return false, "You're too far from your storage."
	end
	return change(player, id, amount, 1, -1)
end

--[[
	Moves items from one player's bag to another's. Both sides are checked before
	either changes and nothing in between yields, so items are never copied or lost.
]]
function Module:Transfer(from: Player, to: Player, id: string, amount: number): (boolean, string?)
	local settings = getConfig()
	local fromInventory = settings.GetInventory(from)
	local toInventory = settings.GetInventory(to)
	-- Giving to yourself would write the second plan over the first and make items.
	if from == to or not fromInventory or not toInventory or not isAmount(amount) then
		return false, nil
	end
	if not Reach.isNear(from, Reach.getPosition(to), GIVE_DISTANCE) then
		return false, "They're too far away."
	end
	local fromAfter, fromProblem =
		InventoryRules.plan(fromInventory, settings.Limits, id, -amount, 0)
	if not fromAfter then
		return false, fromProblem
	end
	local toAfter = InventoryRules.plan(toInventory, settings.Limits, id, amount, 0)
	if not toAfter then
		return false, "Their bag is full."
	end
	commit(from, fromInventory, fromAfter)
	commit(to, toInventory, toAfter)
	settings.OnExchanged(from)
	settings.OnExchanged(to)
	return true, nil
end

--[[
	Swaps items between two bags, all of them or none. What each gives leaves first, so
	two full bags can still trade.
]]
function Module:Exchange(
	first: Player,
	firstItems: { [string]: number },
	second: Player,
	secondItems: { [string]: number }
): (boolean, string?)
	local settings = getConfig()
	local firstBefore, secondBefore = settings.GetInventory(first), settings.GetInventory(second)
	if first == second or not firstBefore or not secondBefore then
		return false, nil
	end
	-- Taking items out comes first, so only the finished bag has to fit.
	local function plan(
		owner: Player,
		before: Inventory,
		out: { [string]: number },
		into: { [string]: number }
	): (Inventory?, string?)
		local after = before
		for _, step in { { Sign = -1, Items = out }, { Sign = 1, Items = into } } do
			for id, amount in step.Items do
				if not isAmount(amount) then
					return nil, nil
				end
				local planned, problem =
					InventoryRules.plan(after, settings.Limits, id, step.Sign * amount, 0)
				if not planned then
					return nil, `{owner.DisplayName}: {problem or "That doesn't work."}`
				end
				after = planned
			end
		end
		return after, nil
	end
	local firstAfter, firstProblem = plan(first, firstBefore, firstItems, secondItems)
	if not firstAfter then
		return false, firstProblem
	end
	local secondAfter, secondProblem = plan(second, secondBefore, secondItems, firstItems)
	if not secondAfter then
		return false, secondProblem
	end
	commit(first, firstBefore, firstAfter)
	commit(second, secondBefore, secondAfter)
	settings.OnExchanged(first)
	settings.OnExchanged(second)
	return true, nil
end

function Module:Drop(player: Player, id: string, amount: number): (boolean, string?)
	local settings = getConfig()
	local inventory = settings.GetInventory(player)
	if not inventory or not isAmount(amount) then
		return false, nil
	end
	local after, problem = InventoryRules.plan(inventory, getLimits(player), id, -amount, 0)
	if not after then
		return false, problem
	end
	if not settings.SpawnDrop(player, id, amount) then
		return false, "You can't drop that here."
	end
	commit(player, inventory, after)
	settings.OnExchanged(player)
	return true, nil
end

--[[
	Runs the listener with the player's equipped items each time they change.
]]
function Module:ObserveEquipment(listener: (player: Player, equipped: { [string]: string? }) -> ())
	table.insert(equipmentListeners, listener)
end

--[[
	Sends the player their inventory and shows what they have equipped. Call it once
	their save has loaded.
]]
function Module:Refresh(player: Player)
	local inventory = getConfig().GetInventory(player)
	if inventory then
		InventoryNetwork.Changed:FireClient(player, inventory)
		for _, listener in equipmentListeners do
			listener(player, inventory.Equipped)
		end
	end
end

-- The only things a client can ask for. None of them makes an item.
const ACTIONS = {
	Equip = function(player: Player, id: string): (boolean, string?)
		local canEquip = getConfig().CanEquip
		if canEquip then
			local isAllowed, reason = canEquip(player)
			if not isAllowed then
				return false, reason
			end
		end
		return Module:SetEquipped(player, id, true)
	end,
	Unequip = function(player: Player, id: string): (boolean, string?)
		return Module:SetEquipped(player, id, false)
	end,
	Store = function(player: Player, id: string, amount: number): (boolean, string?)
		return Module:Store(player, id, amount)
	end,
	Take = function(player: Player, id: string, amount: number): (boolean, string?)
		return Module:Take(player, id, amount)
	end,
	Drop = function(player: Player, id: string, amount: number): (boolean, string?)
		return Module:Drop(player, id, amount)
	end,
	Give = function(player: Player, id: string, amount: number, to: unknown): (boolean, string?)
		if typeof(to) ~= "Instance" or not to:IsA("Player") then
			return false, nil
		end
		local wasGiven, problem = Module:Transfer(player, to, id, amount)
		if wasGiven then
			local name = (getConfig().Limits.Items[id] :: InventoryRules.Item).Name
			getConfig().Notify(to, `{player.DisplayName} gave you {amount} {name}.`)
			return true, `You gave {to.DisplayName} {amount} {name}.`
		end
		return false, problem
	end,
} :: {
	[string]: ((
		player: Player,
		id: string,
		amount: number,
		target: unknown
	) -> (boolean, string?))?,
}

--[[
	Handles one request from a client. Nothing in it is trusted.
]]
function Module:HandleRequest(
	player: Player,
	action: unknown,
	id: unknown,
	amount: unknown,
	target: unknown
)
	if not limiter:Allow(player) then
		return
	end
	if typeof(action) ~= "string" or typeof(id) ~= "string" or typeof(amount) ~= "number" then
		return
	end
	local run = ACTIONS[action]
	if not run or not Reach.getPosition(player) then
		return
	end
	local _, message = run(player, id, amount, target)
	if message then
		getConfig().Notify(player, message)
	end
end

function Module:Start()
	InventoryNetwork.Request.OnServerEvent:Connect(function(player, action, id, amount, target)
		Module:HandleRequest(player, action, id, amount, target)
	end)
	Players.PlayerRemoving:Connect(function(player)
		openStorages[player] = nil
	end)
end

return Module

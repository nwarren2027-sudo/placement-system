--!strict

const Players = game:GetService("Players")

const InventoryNetwork = require("./InventoryNetwork")
const InventoryRules = require("./InventoryRules")

type Inventory = InventoryRules.Inventory
type Window = { Start: number, Count: number }
export type Config = {
	Limits: InventoryRules.Limits,
	-- The player's saved inventory, or nil while it can't be changed.
	GetInventory: (player: Player) -> Inventory?,
	Notify: (player: Player, message: string) -> (),
	-- Puts a dropped item in the world. Returns false when it can't, and the item is kept.
	SpawnDrop: (player: Player, id: string, amount: number) -> boolean,
	-- Called after items move between a player and the world or another player.
	OnExchanged: (player: Player) -> (),
}

const MAX_AMOUNT = 1000
const GIVE_DISTANCE = 12
const STORAGE_DISTANCE = 16
-- A slow connection delivers several honest requests at once, so a burst is fine.
const MAX_REQUESTS_PER_SECOND = 15

local Module = {}

local config = nil :: Config?
local openStorages = {} :: { [Player]: Vector3? }
local requestWindows = {} :: { [Player]: Window? }
local equipmentListeners = {} :: { (player: Player, equipped: { [string]: string? }) -> () }

local function getConfig(): Config
	if not config then
		error("InventoryServerService:Configure must be called first")
	end
	return config
end

-- Every change goes through here. Rejects fractions, NaN, and amounts below one.
local function isAmount(amount: number): boolean
	return amount >= 1 and amount <= MAX_AMOUNT and amount % 1 == 0
end

local function getPosition(player: Player): Vector3?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function isNear(player: Player, position: Vector3?, distance: number): boolean
	local from = getPosition(player)
	return from ~= nil and position ~= nil and (from - position).Magnitude <= distance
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
	local after, problem =
		InventoryRules.plan(inventory, settings.Limits, id, bagSign * amount, storageSign * amount)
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
	if not isNear(player, openStorages[player], STORAGE_DISTANCE) then
		return false, "You're too far from your storage."
	end
	return change(player, id, amount, -1, 1)
end

function Module:Take(player: Player, id: string, amount: number): (boolean, string?)
	if not isNear(player, openStorages[player], STORAGE_DISTANCE) then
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
	if not isNear(from, getPosition(to), GIVE_DISTANCE) then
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

function Module:Drop(player: Player, id: string, amount: number): (boolean, string?)
	local settings = getConfig()
	local inventory = settings.GetInventory(player)
	if not inventory or not isAmount(amount) then
		return false, nil
	end
	local after, problem = InventoryRules.plan(inventory, settings.Limits, id, -amount, 0)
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
	local now = os.clock()
	local window: Window = requestWindows[player] or { Start = now, Count = 0 }
	requestWindows[player] = window
	if now - window.Start >= 1 then
		window.Start = now
		window.Count = 0
	end
	window.Count += 1
	if window.Count > MAX_REQUESTS_PER_SECOND then
		return
	end
	if typeof(action) ~= "string" or typeof(id) ~= "string" or typeof(amount) ~= "number" then
		return
	end
	local run = ACTIONS[action]
	if not run or not getPosition(player) then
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
		requestWindows[player] = nil
	end)
end

return Module

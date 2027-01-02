--!strict

export type Item = {
	Name: string,
	MaxStack: number,
	-- The equipment slot this item goes in, if it can be equipped.
	EquipSlot: string?,
	-- Bag slots gained while it is equipped.
	ExtraSlots: number?,
	-- Too risky for anyone to keep for the player, so it has to stay in the bag.
	IsContraband: boolean?,
	-- Counts toward how much gear fits on one person.
	IsGear: boolean?,
}
export type Limits = {
	Items: { [string]: Item? },
	BagSlots: number,
	StorageSlots: number,
	-- How many pieces of gear one person can carry. Storage holds the rest.
	Gear: number?,
}
-- Equipped items stay counted in Items. Equipped maps an equipment slot to an item id.
export type Inventory = {
	Items: { [string]: number? },
	Equipped: { [string]: string? },
	Storage: { [string]: number? },
}

local Module = {}

-- A saved item the game no longer has takes no room, so it can't block the player.
function Module.countSlots(items: { [string]: number? }, limits: Limits): number
	local slots = 0
	for id, amount in items do
		local item = limits.Items[id]
		if item and amount then
			slots += math.ceil(amount / item.MaxStack)
		end
	end
	return slots
end

function Module.getBagSlots(inventory: Inventory, limits: Limits): number
	local slots = limits.BagSlots
	for _, id in inventory.Equipped do
		local item = id and limits.Items[id]
		slots += item and item.ExtraSlots or 0
	end
	return slots
end

local function countGear(items: { [string]: number? }, limits: Limits): number
	local count = 0
	for id, amount in items do
		local item = limits.Items[id]
		if item and item.IsGear and amount then
			count += amount
		end
	end
	return count
end

-- The change is allowed when it fits, or when it makes an already overfull space no worse. A
-- lowered limit must not stop players from emptying what they have.
local function getProblem(before: Inventory, after: Inventory, limits: Limits): string?
	local function getExcess(inventory: Inventory): (number, number)
		return Module.countSlots(inventory.Items, limits) - Module.getBagSlots(inventory, limits),
			Module.countSlots(inventory.Storage, limits) - limits.StorageSlots
	end
	local bagBefore, storageBefore = getExcess(before)
	local bagAfter, storageAfter = getExcess(after)
	if bagAfter > math.max(0, bagBefore) then
		return "Not enough room in the bag."
	end
	if storageAfter > math.max(0, storageBefore) then
		return "Not enough room in storage."
	end
	local gearAfter = countGear(after.Items, limits)
	local gearLimit = limits.Gear or math.huge
	if gearAfter > math.max(gearLimit, countGear(before.Items, limits)) then
		return `Only {gearLimit} pieces of gear fit in a bag. Store or drop one first.`
	end
	return nil
end

local function copy(inventory: Inventory): Inventory
	return {
		Items = table.clone(inventory.Items),
		Equipped = table.clone(inventory.Equipped),
		Storage = table.clone(inventory.Storage),
	}
end

--[[
	Works out the inventory after the item's count in the bag and in storage changes
	by these amounts. Returns nil and the reason when it isn't allowed. Changes
	nothing, so a caller can check two players before changing either.
]]
function Module.plan(
	inventory: Inventory,
	limits: Limits,
	id: string,
	bagChange: number,
	storageChange: number
): (Inventory?, string?)
	if not limits.Items[id] then
		return nil, "That item doesn't exist."
	end
	local after = copy(inventory)
	local inBag = (after.Items[id] or 0) + bagChange
	local inStorage = (after.Storage[id] or 0) + storageChange
	if inBag < 0 or inStorage < 0 then
		return nil, "There aren't that many."
	end
	after.Items[id] = if inBag > 0 then inBag else nil
	after.Storage[id] = if inStorage > 0 then inStorage else nil
	if inBag == 0 then
		for slot, equipped in after.Equipped do
			if equipped == id then
				after.Equipped[slot] = nil
			end
		end
	end
	local problem = getProblem(inventory, after, limits)
	if problem then
		return nil, problem
	end
	return after, nil
end

--[[
	Works out the inventory after the item is put on, or taken off if it is on.
]]
function Module.planEquip(
	inventory: Inventory,
	limits: Limits,
	id: string,
	isEquipped: boolean
): (Inventory?, string?)
	local item = limits.Items[id]
	local slot = item and item.EquipSlot
	if not slot then
		return nil, "You can't equip that."
	end
	if (inventory.Items[id] or 0) < 1 then
		return nil, "You don't have that."
	end
	local after = copy(inventory)
	if isEquipped then
		after.Equipped[slot] = id
	elseif after.Equipped[slot] == id then
		after.Equipped[slot] = nil
	end
	local problem = getProblem(inventory, after, limits)
	if problem then
		return nil, problem
	end
	return after, nil
end

return Module

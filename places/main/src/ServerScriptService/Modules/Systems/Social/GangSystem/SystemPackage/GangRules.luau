--!strict

--[[
	What a gang is, and who may change what. Each change takes a gang as it is saved and
	returns the new one, or nil and why not. Nothing here yields or changes its input, so a
	change can be tried again when another server was quicker.
]]

export type Rank = "Member" | "Captain" | "Underboss" | "Leader"
export type Member = { Name: string, Rank: Rank }
export type Gang = {
	Id: string,
	-- Goes up with every change, so that an older copy never replaces a newer one.
	Version: number,
	Name: string,
	-- From the game's catalog.
	Emblem: string,
	Color: string,
	Funds: number,
	-- By user id, as text, because saved keys have to be.
	Members: { [string]: Member },
	-- The last transfer of each user, so that one tried twice counts once.
	LastTransfers: { [string]: string },
	-- The building they own. Only an owner has any of what follows.
	Headquarters: string?,
	-- Levels by id. They stay with the gang when it moves.
	Upgrades: { [string]: number }?,
	-- The shared items, by item id.
	Stash: { [string]: number }?,
	-- The lowest rank for each of these, where the leader changed it.
	Permissions: { [string]: Rank }?,
	-- In os.time(): until when nobody can raid them, until when a raid keeps their money
	-- where it is, and from when they can raid again.
	SafeUntil: number?,
	FrozenUntil: number?,
	RaidReadyAt: number?,
	-- See GangProgress. Counts are by activity id, and Today holds those of Day, which
	-- counts days since 1970.
	Progress: {
		Reputation: number,
		Totals: { [string]: number },
		Day: number,
		Today: { [string]: number },
	}?,
	-- Nobody is left. Kept so that other servers find out.
	IsGone: boolean?,
}
export type Invite = {
	GangId: string,
	GangName: string,
	Emblem: string,
	Color: string,
	From: string,
}
-- What a player's screen shows.
export type View = { Gang: Gang?, Invites: { Invite } }
export type Permission =
	"Invite"
	| "Remove"
	| "Withdraw"
	| "ChangeLook"
	| "UseStash"
	| "Upgrade"
	| "Raid"
	| "ManageHeadquarters"
--[[
	Money and items on their way between a member and the gang. Above zero goes to the
	gang, and below zero comes out of it.
]]
export type Transfer = { Id: string, GangId: string, Amount: number, Items: { [string]: number }? }

local Module = {}

-- Each level of the Crew upgrade adds to the first, and each of Stash is one step on.
const MAX_MEMBERS, MEMBERS_PER_LEVEL = 12, 2
const STASH_SIZES = { 50, 100, 200, 400 }
Module.UpgradeLevels = { Crew = 4, Stash = #STASH_SIZES - 1, Garage = 1 } :: { [string]: number? }
-- What the leader can hand to other ranks.
Module.Delegated = { "Invite", "Withdraw", "UseStash", "Upgrade", "Raid" } :: { Permission }
Module.MaxFunds = 1e9
Module.Ranks = { "Member", "Captain", "Underboss", "Leader" } :: { Rank }
-- The lowest rank that may do it.
const NEEDED = {
	Invite = "Captain",
	Remove = "Underboss",
	Withdraw = "Underboss",
	ChangeLook = "Leader",
	UseStash = "Captain",
	Upgrade = "Underboss",
	Raid = "Captain",
	ManageHeadquarters = "Leader",
} :: { [string]: Rank }
const NOT_ALLOWED = "Your rank can't do that."
const NOT_MEMBER = "They aren't in the gang anymore."
const TOO_POOR = "The gang doesn't have that much money."
const FUNDS_FULL = "The gang can't hold that much money."

local function getOrder(rank: Rank): number
	return table.find(Module.Ranks, rank) or 0
end

local function copy(gang: Gang): Gang
	local new = table.clone(gang)
	new.Version += 1
	new.Members, new.LastTransfers = {}, table.clone(gang.LastTransfers)
	for id, member in gang.Members do
		new.Members[id] = table.clone(member)
	end
	return new
end
Module.copy = copy

function Module.getMember(gang: Gang, userId: number): Member?
	return if gang.IsGone then nil else gang.Members[tostring(userId)]
end

function Module.countMembers(gang: Gang): number
	local count = 0
	for _ in gang.Members do
		count += 1
	end
	return count
end

function Module.getLevel(gang: Gang, upgrade: string): number
	return gang.Upgrades and gang.Upgrades[upgrade] or 0
end

function Module.getMaxMembers(gang: Gang): number
	return MAX_MEMBERS + Module.getLevel(gang, "Crew") * MEMBERS_PER_LEVEL
end

-- How many items the stash holds.
function Module.getStashSize(gang: Gang): number
	return STASH_SIZES[Module.getLevel(gang, "Stash") + 1]
end

function Module.countStash(gang: Gang): number
	local count = 0
	for _, amount in gang.Stash or {} :: { [string]: number } do
		count += amount
	end
	return count
end

function Module.getNeededRank(gang: Gang, permission: Permission): Rank
	return gang.Permissions and gang.Permissions[permission] or NEEDED[permission]
end

function Module.can(gang: Gang, rank: Rank, permission: Permission): boolean
	return getOrder(rank) >= getOrder(Module.getNeededRank(gang, permission))
end

-- Whether this user is in the gang and may do it.
local function isAllowed(gang: Gang, userId: number, permission: Permission): boolean
	local member = Module.getMember(gang, userId)
	return member ~= nil and Module.can(gang, member.Rank, permission)
end
Module.isAllowed = isAllowed

-- Whether someone of this rank may give a member of oldRank a new one.
function Module.canSetRank(actor: Rank, oldRank: Rank, newRank: Rank): boolean
	return getOrder(actor) >= getOrder("Underboss")
		and getOrder(oldRank) < getOrder(actor)
		and oldRank ~= newRank
		-- Only leaders hand over their own rank.
		and (getOrder(newRank) < getOrder(actor) or actor == "Leader")
end

function Module.canRemove(actor: Rank, rank: Rank): boolean
	return getOrder(actor) >= getOrder(NEEDED.Remove) and getOrder(rank) < getOrder(actor)
end

function Module.create(id: string, name: string, emblem: string, color: string): Gang
	return {
		Id = id,
		Version = 0,
		Name = name,
		Emblem = emblem,
		Color = color,
		Funds = 0,
		Members = {},
		LastTransfers = {},
	}
end

-- The first one in leads.
function Module.join(gang: Gang, userId: number, name: string): (Gang?, string?)
	if gang.IsGone then
		return nil, "That gang is gone."
	elseif Module.getMember(gang, userId) then
		return gang, nil
	end
	local count = Module.countMembers(gang)
	if count >= Module.getMaxMembers(gang) then
		return nil, `{gang.Name} is full.`
	end
	local new = copy(gang)
	new.Members[tostring(userId)] = {
		Name = name,
		Rank = if count == 0 then "Leader" else "Member",
	}
	return new, nil
end

function Module.leave(gang: Gang, userId: number): (Gang?, string?)
	local member = Module.getMember(gang, userId)
	if not member then
		return gang, nil
	end
	local isLast = Module.countMembers(gang) == 1
	if member.Rank == "Leader" and not isLast then
		return nil, "Make someone else the leader before you go."
	elseif isLast and gang.Funds > 0 then
		return nil, "Take the gang's money out first. The gang ends when you go."
	elseif isLast and gang.Headquarters then
		return nil, "Sell the headquarters first. The gang ends when you go."
	end
	local new = copy(gang)
	new.Members[tostring(userId)] = nil
	new.IsGone = if isLast then true else nil
	return new, nil
end

function Module.remove(gang: Gang, actorId: number, userId: number): (Gang?, string?)
	local actor, member = Module.getMember(gang, actorId), Module.getMember(gang, userId)
	if not member then
		return nil, NOT_MEMBER
	elseif not actor or not Module.canRemove(actor.Rank, member.Rank) then
		return nil, NOT_ALLOWED
	end
	local new = copy(gang)
	new.Members[tostring(userId)] = nil
	return new, nil
end

-- A leader who makes someone else the leader becomes the underboss.
function Module.setRank(gang: Gang, actorId: number, userId: number, rank: Rank): (Gang?, string?)
	local actor, member = Module.getMember(gang, actorId), Module.getMember(gang, userId)
	if not member then
		return nil, NOT_MEMBER
	elseif not actor or not Module.canSetRank(actor.Rank, member.Rank, rank) then
		return nil, NOT_ALLOWED
	end
	local new = copy(gang)
	new.Members[tostring(userId)].Rank = rank
	if rank == "Leader" then
		new.Members[tostring(actorId)].Rank = "Underboss"
	end
	return new, nil
end

function Module.setLook(
	gang: Gang,
	actorId: number,
	emblem: string,
	color: string
): (Gang?, string?)
	if not isAllowed(gang, actorId, "ChangeLook") then
		return nil, NOT_ALLOWED
	end
	local new = copy(gang)
	new.Emblem, new.Color = emblem, color
	return new, nil
end

-- As much of the amount as fits.
function Module.addFunds(gang: Gang, amount: number): (Gang?, string?)
	if gang.IsGone then
		return nil, NOT_MEMBER
	end
	local new = copy(gang)
	new.Funds = math.min(new.Funds + amount, Module.MaxFunds)
	return new, nil
end

-- As much of the amount as they have.
function Module.takeFunds(gang: Gang, amount: number): (Gang?, string?)
	if gang.IsGone then
		return nil, NOT_MEMBER
	end
	local new = copy(gang)
	new.Funds = math.max(new.Funds - amount, 0)
	return new, nil
end

-- Marks a gang that is about to be raided.
function Module.beRaided(
	gang: Gang,
	now: number,
	seconds: number,
	safeSeconds: number
): (Gang?, string?)
	if gang.IsGone or not gang.Headquarters or now < (gang.SafeUntil or 0) then
		return nil, "They can't be raided right now."
	end
	local new = copy(gang)
	new.FrozenUntil = now + seconds
	new.SafeUntil = now + safeSeconds
	return new, nil
end

-- Marks a gang that starts a raid. It gives up its own safety.
function Module.startRaid(gang: Gang, now: number, restSeconds: number): (Gang?, string?)
	if gang.IsGone or not gang.Headquarters or now < (gang.RaidReadyAt or 0) then
		return nil, "Your gang can't raid right now."
	end
	local new = copy(gang)
	new.RaidReadyAt = now + restSeconds
	new.SafeUntil = nil
	return new, nil
end

-- Lets everyone from this rank up do something that was for other ranks before.
function Module.setPermission(
	gang: Gang,
	actorId: number,
	permission: Permission,
	rank: Rank
): (Gang?, string?)
	local actor = Module.getMember(gang, actorId)
	if not actor or actor.Rank ~= "Leader" or not table.find(Module.Delegated, permission) then
		return nil, NOT_ALLOWED
	end
	local new = copy(gang)
	local permissions: { [string]: Rank } = table.clone(gang.Permissions or {})
	permissions[permission] = rank
	new.Permissions = permissions
	return new, nil
end

-- Buys a building with the gang's money.
function Module.buyHeadquarters(
	gang: Gang,
	actorId: number,
	id: string,
	price: number
): (Gang?, string?)
	if not isAllowed(gang, actorId, "ManageHeadquarters") then
		return nil, NOT_ALLOWED
	elseif gang.Headquarters == id then
		return gang, nil
	elseif gang.Headquarters then
		return nil, "Sell your other headquarters first."
	elseif gang.Funds < price then
		return nil, TOO_POOR
	end
	local new = copy(gang)
	new.Funds -= price
	new.Headquarters = id
	return new, nil
end

-- Upgrades stay with the gang, for its next building.
function Module.sellHeadquarters(
	gang: Gang,
	actorId: number,
	id: string,
	refund: number
): (Gang?, string?)
	if not isAllowed(gang, actorId, "ManageHeadquarters") then
		return nil, NOT_ALLOWED
	elseif gang.Headquarters ~= id then
		return gang, nil
	elseif Module.countStash(gang) > 0 then
		return nil, "Take everything out of the stash first."
	elseif gang.Funds + refund > Module.MaxFunds then
		return nil, FUNDS_FULL
	end
	local new = copy(gang)
	new.Funds += refund
	new.Headquarters = nil
	return new, nil
end

-- level is the one to reach, so that a second try can't buy the next one too.
function Module.upgrade(
	gang: Gang,
	actorId: number,
	upgrade: string,
	level: number,
	price: number
): (Gang?, string?)
	local current = Module.getLevel(gang, upgrade)
	if not isAllowed(gang, actorId, "Upgrade") then
		return nil, NOT_ALLOWED
	elseif not gang.Headquarters then
		return nil, "Your gang needs a headquarters first."
	elseif level > (Module.UpgradeLevels[upgrade] or 0) or level ~= current + 1 then
		return gang, nil
	elseif gang.Funds < price then
		return nil, TOO_POOR
	end
	local new = copy(gang)
	new.Funds -= price
	local upgrades = table.clone(gang.Upgrades or {})
	upgrades[upgrade] = level
	new.Upgrades = upgrades
	return new, nil
end

-- Moves the stash's items, all of them or none. Returns what it holds then.
local function moveItems(gang: Gang, items: { [string]: number }): ({ [string]: number }?, string?)
	local stash: { [string]: number? } = table.clone(gang.Stash or {}) :: any
	local isAdding, count = false, Module.countStash(gang)
	for id, change in items do
		local left = (stash[id] or 0) + change
		if left < 0 then
			return nil, "Someone took that out of the stash already."
		end
		stash[id] = if left > 0 then left else nil
		count += change
		isAdding = isAdding or change > 0
	end
	if isAdding and count > Module.getStashSize(gang) then
		return nil, "The stash is full."
	end
	return stash :: { [string]: number }, nil
end

-- Counts each transfer once, however often it is tried.
function Module.transfer(
	gang: Gang,
	userId: number,
	transfer: Transfer,
	now: number
): (Gang?, string?)
	if gang.LastTransfers[tostring(userId)] == transfer.Id then
		return gang, nil
	end
	local amount, items = transfer.Amount, transfer.Items
	if not Module.getMember(gang, userId) then
		return nil, "You aren't in that gang anymore."
	elseif amount < 0 and not isAllowed(gang, userId, "Withdraw") then
		return nil, NOT_ALLOWED
	elseif amount < 0 and now < (gang.FrozenUntil or 0) then
		return nil, "Nobody can take money out during a raid."
	elseif items and not (gang.Headquarters and isAllowed(gang, userId, "UseStash")) then
		return nil, NOT_ALLOWED
	elseif gang.Funds + amount < 0 then
		return nil, TOO_POOR
	elseif gang.Funds + amount > Module.MaxFunds then
		return nil, FUNDS_FULL
	end
	local new = copy(gang)
	if items then
		local stash, problem = moveItems(gang, items)
		if not stash then
			return nil, problem
		end
		new.Stash = stash
	end
	new.Funds += amount
	new.LastTransfers[tostring(userId)] = transfer.Id
	return new, nil
end

return Module

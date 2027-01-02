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
export type Permission = "Invite" | "Remove" | "Withdraw" | "ChangeLook"

local Module = {}

Module.MaxMembers = 12
Module.MaxFunds = 1e9
Module.Ranks = { "Member", "Captain", "Underboss", "Leader" } :: { Rank }
-- The lowest rank that may do it.
const NEEDED = {
	Invite = "Captain",
	Remove = "Underboss",
	Withdraw = "Underboss",
	ChangeLook = "Leader",
} :: { [Permission]: Rank }
const NOT_ALLOWED = "Your rank can't do that."
const NOT_MEMBER = "They aren't in the gang anymore."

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

function Module.can(rank: Rank, permission: Permission): boolean
	return getOrder(rank) >= getOrder(NEEDED[permission])
end

-- Whether someone of this rank may give a member of oldRank a new one.
function Module.canSetRank(actor: Rank, oldRank: Rank, newRank: Rank): boolean
	return getOrder(actor) >= getOrder("Underboss")
		and getOrder(oldRank) < getOrder(actor)
		and oldRank ~= newRank
		-- Only leaders hand over their own rank.
		and (getOrder(newRank) < getOrder(actor) or actor == "Leader")
end

function Module.canRemove(actor: Rank, rank: Rank): boolean
	return Module.can(actor, "Remove") and getOrder(rank) < getOrder(actor)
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
	if count >= Module.MaxMembers then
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
	local actor = Module.getMember(gang, actorId)
	if not actor or not Module.can(actor.Rank, "ChangeLook") then
		return nil, NOT_ALLOWED
	end
	local new = copy(gang)
	new.Emblem, new.Color = emblem, color
	return new, nil
end

-- Puts money in, or takes it out when amount is below zero.
function Module.transfer(
	gang: Gang,
	transferId: string,
	userId: number,
	amount: number
): (Gang?, string?)
	if gang.LastTransfers[tostring(userId)] == transferId then
		return gang, nil
	end
	local member = Module.getMember(gang, userId)
	if not member then
		return nil, "You aren't in that gang anymore."
	elseif amount < 0 and not Module.can(member.Rank, "Withdraw") then
		return nil, NOT_ALLOWED
	elseif gang.Funds + amount < 0 then
		return nil, "The gang doesn't have that much."
	elseif gang.Funds + amount > Module.MaxFunds then
		return nil, "The gang can't hold that much."
	end
	local new = copy(gang)
	new.Funds += amount
	new.LastTransfers[tostring(userId)] = transferId
	return new, nil
end

return Module

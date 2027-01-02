--!strict

--[[
	The homes players own. Each address can belong to many players at once: everyone who
	enters one goes into a private copy that belongs to its owner, which is there only
	while someone is inside.
]]

const Players = game:GetService("Players")

const PropertyNetwork = require("./PropertyNetwork")
const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")

-- One piece of furniture, from the middle of its home. Turn is in degrees.
export type Piece = { Kind: string, X: number, Y: number, Z: number, Turn: number }
--[[
	One saved home. Keys maps the user ids of those with a key to their names. What is
	after it belongs to DecorServerService.
]]
export type Deed = {
	AcquiredAt: number,
	IsOpen: boolean?,
	Keys: { [string]: string }?,
	Furniture: { [string]: Piece }?,
	Styles: { [string]: string }?,
	Upgrades: { [string]: number }?,
}
export type Owned = { [string]: Deed? }
export type Property = { Name: string, Price: number, [string]: any }
export type Host = { UserId: number, Name: string, CanEnter: boolean }
export type Config = {
	Properties: { [string]: Property? },
	-- The part of its price that a home sells back for.
	SaleShare: number,
	-- The player's saved homes, or nil while they can't be changed.
	GetOwned: (player: Player) -> Owned?,
	-- Charges the player and calls deliver, both or neither.
	Purchase: (
		player: Player,
		property: Property,
		deliver: () -> (boolean, string?)
	) -> (boolean, string?),
	-- Pays the player for a home they sell. Returns false when it can't.
	Refund: (player: Player, property: Property, amount: number) -> boolean,
	-- Builds the inside of a home, and returns it with where people come in.
	CreateHome: (
		owner: Player,
		propertyId: string,
		deed: Deed,
		door: Vector3
	) -> (Model?, CFrame?),
	RemoveHome: (model: Model) -> (),
	-- Takes the player there. Yields until they have arrived.
	MoveAsync: (player: Player, frame: CFrame) -> (),
	Notify: (player: Player, message: string) -> (),
	-- Called when the player goes into a home, and with nil when they are out of it.
	OnStayChanged: (player: Player, home: Home?) -> (),
	-- Called with the deed of a home the player has just sold.
	OnSold: (player: Player, deed: Deed) -> (),
	-- Called after any of the player's deeds changes.
	OnChanged: (player: Player) -> (),
}
export type Home = { Owner: Player, Id: string, Model: Model, Entrance: CFrame }
type Stay = { Home: Home, ReturnTo: CFrame }

const VISIT_DISTANCE = 16
const MAX_KEYS = 20
const TOO_FAR = "You're too far from the door."

local Module = {}

local config = nil :: Config?
local residents = {} :: { [number]: Player? }
local visits = {} :: { [Player]: { Id: string, Position: Vector3 }? }
local homes = {} :: { Home }
local guests = {} :: { [Player]: Stay? }
local moving = {} :: { [Player]: boolean? }
local limiter = RateLimiter.new(10)

local function getConfig(): Config
	if not config then
		error("PropertyServerService:Configure must be called first")
	end
	return config
end

local function getDeed(player: Player, propertyId: string): Deed?
	local owned = getConfig().GetOwned(player)
	return owned and owned[propertyId]
end

local function canEnter(player: Player, owner: Player, propertyId: string): boolean
	local deed = getDeed(owner, propertyId)
	if not deed then
		return false
	end
	local hasKey = deed.Keys ~= nil and deed.Keys[tostring(player.UserId)] ~= nil
	return player == owner or deed.IsOpen == true or hasKey
end

--[[
	Sets where homes are saved and how they appear. Call it once, from a setup's Init.
]]
function Module:Configure(newConfig: Config)
	config = newConfig
end

-- Sends the player their homes. Call it once their save has loaded.
function Module:Refresh(player: Player)
	residents[player.UserId] = player
	local deeds = {}
	for id, deed in (getConfig().GetOwned(player) or {}) :: { [string]: Deed } do
		-- Without the furniture, which is long and already there to see.
		deeds[id] = { AcquiredAt = deed.AcquiredAt, IsOpen = deed.IsOpen, Keys = deed.Keys }
	end
	PropertyNetwork.Changed:FireClient(player, deeds)
end

-- Saves a change to one of the player's deeds.
function Module:Commit(player: Player)
	getConfig().OnChanged(player)
	Module:Refresh(player)
end

-- Everyone else in the game with a home at this address.
local function getHosts(player: Player, propertyId: string): { Host }
	local hosts = {}
	for userId, owner in residents :: { [number]: Player } do
		if owner ~= player and getDeed(owner, propertyId) then
			table.insert(hosts, {
				UserId = userId,
				Name = owner.DisplayName,
				CanEnter = canEnter(player, owner, propertyId),
			})
		end
	end
	return hosts
end

-- Lets the player buy, sell, and enter this property while they stay near its door.
function Module:OpenDoor(player: Player, propertyId: string, position: Vector3)
	if not getConfig().Properties[propertyId] then
		return
	end
	visits[player] = { Id = propertyId, Position = position }
	PropertyNetwork.Opened:FireClient(
		player,
		propertyId,
		position,
		VISIT_DISTANCE,
		getHosts(player, propertyId)
	)
end

local function isAtDoor(player: Player, propertyId: string): boolean
	local visit = visits[player]
	return visit ~= nil
		and visit.Id == propertyId
		and Reach.isNear(player, visit.Position, VISIT_DISTANCE)
end

-- One move at a time, so that being sent out never loses a race with coming in.
local function moveAsync(player: Player, frame: CFrame)
	while moving[player] do
		task.wait()
	end
	moving[player] = true
	getConfig().MoveAsync(player, frame)
	moving[player] = nil
end

local function removeIfEmpty(home: Home)
	for _, stay in guests do
		if stay and stay.Home == home then
			return
		end
	end
	local index = table.find(homes, home)
	if index then
		table.remove(homes, index)
		getConfig().RemoveHome(home.Model)
	end
end

local function findHome(owner: Player, propertyId: string): Home?
	for _, home in homes do
		if home.Owner == owner and home.Id == propertyId then
			return home
		end
	end
	return nil
end

local function setStay(player: Player, stay: Stay?)
	guests[player] = stay
	getConfig().OnStayChanged(player, stay and stay.Home)
end

-- The home the player is in and its deed, if it is their own.
function Module:GetOwnHome(player: Player): (Home?, Deed?)
	local stay = guests[player]
	if not stay or stay.Home.Owner ~= player then
		return nil, nil
	end
	return stay.Home, getDeed(player, stay.Home.Id)
end

-- The home goes only once its last guest has left it, or the floor would drop from under them.
function Module:Leave(player: Player)
	local stay = guests[player]
	if not stay then
		return
	end
	setStay(player, nil)
	task.spawn(function()
		moveAsync(player, stay.ReturnTo)
		removeIfEmpty(stay.Home)
	end)
end

-- Sends out everyone who may no longer be in this home.
local function sendOut(owner: Player, propertyId: string)
	for guest, stay in guests :: any do
		local isHere = stay.Home.Owner == owner and stay.Home.Id == propertyId
		if isHere and not canEnter(guest, owner, propertyId) then
			Module:Leave(guest)
			getConfig().Notify(guest, `{owner.DisplayName} closed their home.`)
		end
	end
end

--[[
	Takes the player from a property's door into the home that this owner has there,
	if they may go in.
]]
function Module:Enter(player: Player, propertyId: string, ownerId: number): (boolean, string?)
	local settings = getConfig()
	local visit, owner = visits[player], residents[ownerId]
	if not visit or not isAtDoor(player, propertyId) then
		return false, TOO_FAR
	end
	if not owner or moving[player] or guests[player] then
		return false, nil
	end
	if not canEnter(player, owner, propertyId) then
		return false, "It's locked. Ask the owner for a key."
	end
	local home = findHome(owner, propertyId)
	if not home then
		local deed = getDeed(owner, propertyId) :: Deed
		local model, entrance = settings.CreateHome(owner, propertyId, deed, visit.Position)
		if not model or not entrance then
			return false, "This home isn't ready yet."
		end
		local newHome = { Owner = owner, Id = propertyId, Model = model, Entrance = entrance }
		table.insert(homes, newHome)
		home = newHome
	end
	const HOME = home :: Home
	setStay(player, { Home = HOME, ReturnTo = (player.Character :: Model):GetPivot() })
	task.spawn(moveAsync, player, HOME.Entrance)
	return true, nil
end

-- Buys the property whose door the player is at. The price is the server's.
function Module:Buy(player: Player, propertyId: string): (boolean, string?)
	local settings = getConfig()
	local property = settings.Properties[propertyId]
	if not property or not isAtDoor(player, propertyId) then
		return false, TOO_FAR
	end
	local wasBought, problem = settings.Purchase(player, property, function()
		local owned = settings.GetOwned(player)
		if not owned or owned[propertyId] then
			return false, nil
		end
		owned[propertyId] = { AcquiredAt = os.time() }
		return true, nil
	end)
	if not wasBought then
		return false, problem
	end
	Module:Commit(player)
	return true, `Welcome home! {property.Name} is yours.`
end

-- Sells the player's home back for part of its price, from its door.
function Module:Sell(player: Player, propertyId: string): (boolean, string?)
	local settings = getConfig()
	local property = settings.Properties[propertyId]
	local owned = settings.GetOwned(player)
	if not property or not isAtDoor(player, propertyId) then
		return false, TOO_FAR
	end
	local deed = owned and owned[propertyId]
	if not owned or not deed then
		return false, nil
	end
	local amount = math.round(property.Price * settings.SaleShare)
	if not settings.Refund(player, property, amount) then
		return false, "You can't carry that much cash. Put some in the bank first."
	end
	owned[propertyId] = nil
	settings.OnSold(player, deed)
	sendOut(player, propertyId)
	Module:Commit(player)
	return true, `You sold {property.Name}.`
end

-- An open home lets anyone in. A locked one lets in its owner and those with a key.
function Module:SetOpen(player: Player, propertyId: string, isOpen: boolean): (boolean, string?)
	local deed = getDeed(player, propertyId)
	if not deed then
		return false, nil
	end
	deed.IsOpen = if isOpen then true else nil
	sendOut(player, propertyId)
	Module:Commit(player)
	return true, if isOpen then "Unlocked. Anyone can visit." else "Locked. Only keys open it."
end

function Module:GiveKey(player: Player, propertyId: string, guestId: number): (boolean, string?)
	local settings = getConfig()
	local deed, guest = getDeed(player, propertyId), residents[guestId]
	local property = settings.Properties[propertyId]
	if not deed or not property or not guest or guest == player then
		return false, nil
	end
	local keys: { [string]: string } = deed.Keys or {}
	local count = 0
	for _ in keys do
		count += 1
	end
	if count >= MAX_KEYS then
		return false, "You've given out every key. Take one back first."
	end
	keys[tostring(guestId)] = guest.Name
	deed.Keys = keys
	Module:Commit(player)
	settings.Notify(guest, `{player.DisplayName} gave you a key to {property.Name}.`)
	return true, `{guest.DisplayName} has a key now.`
end

-- Works for someone who isn't in the game too.
function Module:TakeKey(player: Player, propertyId: string, guestId: number): (boolean, string?)
	local deed = getDeed(player, propertyId)
	local keys = deed and deed.Keys
	local name = keys and keys[tostring(guestId)]
	if not keys or not name then
		return false, nil
	end
	keys[tostring(guestId)] = nil
	sendOut(player, propertyId)
	Module:Commit(player)
	return true, `{name}'s key no longer works.`
end

--[[
	Handles one request from a client. Nothing in it is trusted.
]]
function Module:HandleRequest(player: Player, action: unknown, propertyId: unknown, userId: unknown)
	if not limiter:Allow(player) or typeof(propertyId) ~= "string" then
		return
	end
	local _, message = false, nil :: string?
	if action == "Buy" then
		_, message = Module:Buy(player, propertyId)
	elseif action == "Sell" then
		_, message = Module:Sell(player, propertyId)
	elseif action == "Lock" or action == "Unlock" then
		_, message = Module:SetOpen(player, propertyId, action == "Unlock")
	elseif typeof(userId) ~= "number" then
		return
	elseif action == "Enter" then
		_, message = Module:Enter(player, propertyId, userId)
	elseif action == "GiveKey" then
		_, message = Module:GiveKey(player, propertyId, userId)
	elseif action == "TakeKey" then
		_, message = Module:TakeKey(player, propertyId, userId)
	end
	if message then
		getConfig().Notify(player, message)
	end
end

-- The player is no longer where they were: they died, or left the game.
function Module:Forget(player: Player)
	local stay = guests[player]
	if stay then
		setStay(player, nil)
		removeIfEmpty(stay.Home)
	end
end

-- Closes the player's homes, sending out whoever is visiting.
function Module:Release(player: Player)
	residents[player.UserId] = nil
	visits[player] = nil
	Module:Forget(player)
	for guest, stay in guests :: any do
		if stay.Home.Owner == player then
			Module:Leave(guest)
			getConfig().Notify(guest, `{player.DisplayName} left, so their home closed.`)
		end
	end
end

function Module:Start()
	PropertyNetwork.Request.OnServerEvent:Connect(function(player, action, propertyId, userId)
		Module:HandleRequest(player, action, propertyId, userId)
	end)
	Players.PlayerRemoving:Connect(function(player)
		Module:Release(player)
		moving[player] = nil
	end)
	local function observe(player: Player)
		player.CharacterAdded:Connect(function()
			Module:Forget(player)
		end)
	end
	Players.PlayerAdded:Connect(observe)
	for _, player in Players:GetPlayers() do
		observe(player)
	end
end

return Module

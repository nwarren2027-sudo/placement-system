--!strict

--[[
	The cars and boats players own. Each is a saved record; at most one per player is out in the
	world at a time, as a model with its owner and lock on it.
]]

const HttpService = game:GetService("HttpService")
const Players = game:GetService("Players")

const GarageNetwork = require("./GarageNetwork")
const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")

-- One saved car. Other systems keep their own fields on it, such as its paint.
export type Car = { Model: string, [string]: any }
export type Owned = { [string]: Car? }
export type Dealer = { Name: string, Prices: { [string]: number? } }
export type Role = "Driver" | "Passenger"
export type Home = "Garage" | "Dock"
export type Config = {
	-- The player's saved cars by id, or nil while they can't be changed.
	GetOwned: (player: Player) -> Owned?,
	-- Charges the player and calls deliver, both or neither.
	Purchase: (
		player: Player,
		modelId: string,
		price: number,
		dealerName: string,
		deliver: () -> (boolean, string?)
	) -> (boolean, string?),
	GetName: (modelId: string) -> string,
	-- A free spot for a model by the dealer or garage at this position, or why there is none.
	FindSpot: (near: Vector3, modelId: string) -> (CFrame?, string?),
	-- Where a model is kept.
	GetHome: (modelId: string) -> Home,
	Spawn: (player: Player, car: Car, frame: CFrame) -> Model?,
	-- Takes a car away, letting out whoever is in it.
	Remove: (model: Model) -> (),
	-- Whether a car is somewhere it can't be driven from, such as the sea floor.
	IsLost: (model: Model) -> boolean,
	Notify: (player: Player, message: string) -> (),
}
type Visit = { Dealer: Dealer?, Home: Home?, Position: Vector3 }
type CarOut = { Id: string, Model: Model }

const OWNER_ATTRIBUTE = "OwnerId"
const LOCKED_ATTRIBUTE = "IsLocked"
const VISIT_DISTANCE = 16
const KEY_DISTANCE = 100
const CHECK_SECONDS = 2
const TOO_FAR = "You're too far away."

local Module = {}

local config = nil :: Config?
local visits = {} :: { [Player]: Visit? }
-- shortcut: one car out per player keeps the streets and the server light; make this a list if
-- players should have several out at once.
local carsOut = {} :: { [Player]: CarOut? }
local limiter = RateLimiter.new(10)

local function getConfig(): Config
	if not config then
		error("GarageServerService:Configure must be called first")
	end
	return config
end

local function getHomeName(modelId: string): string
	return string.lower(getConfig().GetHome(modelId))
end

--[[
	Sets where cars are saved and how they appear. Call it once, from a setup's Init.
]]
function Module:Configure(newConfig: Config)
	config = newConfig
end

-- Sends the player their cars. Call it once their save has loaded.
function Module:Refresh(player: Player)
	local out = carsOut[player]
	GarageNetwork.Changed:FireClient(
		player,
		getConfig().GetOwned(player) or {},
		out and out.Id,
		out ~= nil and out.Model:GetAttribute(LOCKED_ATTRIBUTE) == true
	)
end

local function openVisit(player: Player, name: string, visit: Visit)
	visits[player] = visit
	GarageNetwork.Opened:FireClient(
		player,
		if visit.Dealer then "Dealer" else visit.Home,
		name,
		visit.Position,
		VISIT_DISTANCE,
		visit.Dealer and visit.Dealer.Prices
	)
end

-- Lets the player buy from this dealer while they stay near, and opens it on their screen.
function Module:OpenDealer(player: Player, dealer: Dealer, position: Vector3)
	openVisit(player, dealer.Name, { Dealer = dealer, Position = position })
end

-- Lets the player bring out and store cars or boats while they stay near this position.
function Module:OpenGarage(player: Player, home: Home, position: Vector3)
	openVisit(player, home, { Home = home, Position = position })
end

-- The dealer or garage the player is at right now.
local function getVisit(player: Player): Visit?
	local visit = visits[player]
	return if visit and Reach.isNear(player, visit.Position, VISIT_DISTANCE) then visit else nil
end

local function putAway(player: Player)
	local out = carsOut[player]
	if out then
		carsOut[player] = nil
		getConfig().Remove(out.Model)
	end
end

-- Puts a car in the world in place of the one the player has out.
local function place(
	player: Player,
	carId: string,
	car: Car,
	frame: CFrame,
	isLocked: boolean
): boolean
	local model = getConfig().Spawn(player, car, frame)
	if not model then
		return false
	end
	putAway(player)
	model:SetAttribute(OWNER_ATTRIBUTE, player.UserId)
	model:SetAttribute(LOCKED_ATTRIBUTE, isLocked)
	carsOut[player] = { Id = carId, Model = model }
	Module:Refresh(player)
	return true
end

local function bringOut(player: Player, carId: string, near: Vector3): (boolean, string?)
	local settings = getConfig()
	local owned = settings.GetOwned(player)
	local car = owned and owned[carId]
	if not car then
		return false, nil
	end
	local frame, problem = settings.FindSpot(near, car.Model)
	if not frame then
		return false, problem
	end
	if not place(player, carId, car, frame, true) then
		return false, "That isn't available right now."
	end
	return true, nil
end

--[[
	The saved record and the model of the car the player has out, or nil when there is none
	or it can't be changed.
]]
function Module:GetCarOut(player: Player): (Car?, Model?)
	local out = carsOut[player]
	local owned = out and getConfig().GetOwned(player)
	local car = out and owned and owned[out.Id]
	if not out or not car then
		return nil, nil
	end
	return car, out.Model
end

function Module:GetPlayersWithCarOut(): { Player }
	local players = {}
	for player in carsOut do
		table.insert(players, player)
	end
	return players
end

-- Makes the car the player has out again, where it stands, after its record changed.
function Module:Rebuild(player: Player)
	local out = carsOut[player]
	local car, model = Module:GetCarOut(player)
	if out and car and model then
		local isLocked = model:GetAttribute(LOCKED_ATTRIBUTE) == true
		place(player, out.Id, car, model:GetPivot(), isLocked)
	end
end

--[[
	Buys one of a dealer's cars for the player, and parks it outside when it can. Only
	the model comes from the client: the dealer and the price are the server's.
]]
function Module:Buy(player: Player, modelId: string): (boolean, string?)
	local settings = getConfig()
	local visit = getVisit(player)
	local dealer = visit and visit.Dealer
	local price = dealer and dealer.Prices[modelId]
	if not visit or not dealer or not price then
		return false, if visit then nil else "You're too far from the desk."
	end
	local carId = HttpService:GenerateGUID(false)
	local wasBought, problem = settings.Purchase(player, modelId, price, dealer.Name, function()
		local owned = settings.GetOwned(player)
		if not owned then
			return false, nil
		end
		owned[carId] = { Model = modelId }
		return true, nil
	end)
	if not wasBought then
		return false, problem
	end
	local isOutside = bringOut(player, carId, visit.Position)
	Module:Refresh(player)
	local name = settings.GetName(modelId)
	if isOutside then
		Module:Locate(player)
	end
	return true,
		if isOutside
			then `The {name} is yours! It's marked on your map.`
			else `The {name} is yours! Pick it up at any {getHomeName(modelId)}.`
end

-- Brings one of the player's cars to the garage they are at, from storage or wherever it is.
function Module:Retrieve(player: Player, carId: string): (boolean, string?)
	local visit = getVisit(player)
	if not visit or visit.Dealer then
		return false, TOO_FAR
	end
	return bringOut(player, carId, visit.Position)
end

-- Puts the player's car away at the garage they are at.
function Module:Store(player: Player): (boolean, string?)
	local visit = getVisit(player)
	if not visit or visit.Dealer then
		return false, TOO_FAR
	end
	if not carsOut[player] then
		return false, nil
	end
	putAway(player)
	Module:Refresh(player)
	return true, nil
end

-- Tells the player where the car they have out is.
function Module:Locate(player: Player)
	local out = carsOut[player]
	if out then
		GarageNetwork.Located:FireClient(player, out.Model:GetPivot().Position)
	end
end

-- Locks or unlocks the car the player has out, from nearby.
function Module:ToggleLock(player: Player): (boolean, string?)
	local out = carsOut[player]
	if not out then
		return false, "Nothing of yours is out."
	end
	if not Reach.isNear(player, out.Model:GetPivot().Position, KEY_DISTANCE) then
		return false, TOO_FAR
	end
	local isLocked = out.Model:GetAttribute(LOCKED_ATTRIBUTE) ~= true
	out.Model:SetAttribute(LOCKED_ATTRIBUTE, isLocked)
	Module:Refresh(player)
	return true, if isLocked then "Locked." else "Unlocked. Others can ride with you."
end

-- How this player may get into a car someone owns, or nil when it is locked to them.
function Module:GetRole(player: Player, model: Model): Role?
	if model:GetAttribute(OWNER_ATTRIBUTE) == player.UserId then
		return "Driver"
	end
	return if model:GetAttribute(LOCKED_ATTRIBUTE) == false then "Passenger" else nil
end

--[[
	Handles one request from a client. Nothing in it is trusted.
]]
function Module:HandleRequest(player: Player, action: unknown, target: unknown)
	if not limiter:Allow(player) then
		return
	end
	local settings = getConfig()
	local _, message = false, nil :: string?
	if action == "ToggleLock" then
		_, message = Module:ToggleLock(player)
	elseif action == "Store" then
		_, message = Module:Store(player)
	elseif action == "Locate" then
		Module:Locate(player)
	elseif action == "Buy" and typeof(target) == "string" then
		_, message = Module:Buy(player, target)
	elseif action == "Retrieve" and typeof(target) == "string" then
		_, message = Module:Retrieve(player, target)
	end
	if message then
		settings.Notify(player, message)
	end
end

-- Returns cars that sank or fell to their owners' garages.
function Module:RecoverLost()
	for player, out in carsOut :: { [Player]: CarOut } do
		if getConfig().IsLost(out.Model) then
			local car = Module:GetCarOut(player)
			local home = if car then getHomeName(car.Model) else "garage"
			putAway(player)
			Module:Refresh(player)
			getConfig().Notify(player, `{out.Model.Name} towed. Pick it up at any {home}.`)
		end
	end
end

-- Takes the player's car off the street. They still own it.
function Module:Release(player: Player)
	visits[player] = nil
	putAway(player)
end

function Module:Start()
	GarageNetwork.Request.OnServerEvent:Connect(function(player, action, target)
		Module:HandleRequest(player, action, target)
	end)
	Players.PlayerRemoving:Connect(function(player)
		Module:Release(player)
	end)
	task.spawn(function()
		while true do
			task.wait(CHECK_SECONDS)
			Module:RecoverLost()
		end
	end)
end

return Module

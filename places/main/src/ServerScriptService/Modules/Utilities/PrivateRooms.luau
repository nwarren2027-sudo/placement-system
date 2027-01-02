--!strict

--[[
	Insides that are copied for whoever owns them and stand high above the city. Each is
	there only while someone is in it. Server only.
]]

-- Straight above the building, so the player's place on the map stays right, and far enough
-- that the city streams out.
const HEIGHT, SPACING = 5000, 120

-- Owner and Id together say which one it is.
export type Place = { Owner: any, Id: string, Model: Model, Entrance: CFrame }
export type Config = {
	-- Takes the player there. Yields until they have arrived.
	MoveAsync: (player: Player, frame: CFrame) -> (),
	RemoveModel: (model: Model) -> (),
	-- Called when the player goes into a place, and with nil when they are out of it.
	OnStayChanged: (player: Player, place: Place?) -> (),
}
type Stay = { Place: Place, ReturnTo: CFrame }

const Module = {}

const Rooms = {}
Rooms.__index = Rooms
export type PrivateRooms = typeof(setmetatable(
	{} :: {
		_Config: Config,
		_Places: { Place },
		_Stays: { [Player]: Stay },
		_Moving: { [Player]: boolean? },
	},
	Rooms
))

local levels = {} :: { [number]: Model? }

function Module.new(config: Config): PrivateRooms
	return setmetatable({
		_Config = config,
		_Places = {},
		_Stays = {},
		_Moving = {},
	}, Rooms) :: any
end

-- Somewhere free above the door for the model, until the model is destroyed.
function Module.findFrame(model: Model, door: Vector3): CFrame
	local level = 1
	while levels[level] do
		level += 1
	end
	levels[level] = model
	model.Destroying:Once(function()
		levels[level] = nil
	end)
	return CFrame.new(door.X, HEIGHT + level * SPACING, door.Z)
end

function Rooms.Find(self: PrivateRooms, owner: any, id: string): Place?
	for _, place in self._Places do
		if place.Owner == owner and place.Id == id then
			return place
		end
	end
	return nil
end

-- The place the player is in.
function Rooms.GetPlace(self: PrivateRooms, player: Player): Place?
	local stay = self._Stays[player]
	return stay and stay.Place
end

function Rooms.GetGuests(self: PrivateRooms): { [Player]: Place }
	local guests = {}
	for player, stay in self._Stays do
		guests[player] = stay.Place
	end
	return guests
end

-- Whether the player is in a place, or on the way in or out of one.
function Rooms.IsBusy(self: PrivateRooms, player: Player): boolean
	return self._Stays[player] ~= nil or self._Moving[player] == true
end

-- One move at a time, so that being sent out never loses a race with coming in.
function Rooms._MoveAsync(self: PrivateRooms, player: Player, frame: CFrame)
	while self._Moving[player] do
		task.wait()
	end
	self._Moving[player] = true
	self._Config.MoveAsync(player, frame)
	self._Moving[player] = nil
end

function Rooms._RemoveIfEmpty(self: PrivateRooms, place: Place)
	for _, stay in self._Stays do
		if stay.Place == place then
			return
		end
	end
	local index = table.find(self._Places, place)
	if index then
		table.remove(self._Places, index)
		self._Config.RemoveModel(place.Model)
	end
end

function Rooms._SetStay(self: PrivateRooms, player: Player, stay: Stay?)
	self._Stays[player] = stay :: any
	self._Config.OnStayChanged(player, stay and stay.Place)
end

function Rooms.Enter(self: PrivateRooms, player: Player, place: Place)
	if not table.find(self._Places, place) then
		table.insert(self._Places, place)
	end
	self:_SetStay(player, {
		Place = place,
		ReturnTo = (player.Character :: Model):GetPivot(),
	})
	task.spawn(function()
		self:_MoveAsync(player, place.Entrance)
	end)
end

-- The place goes only once its last guest has left it, or the floor would drop from under them.
function Rooms.Leave(self: PrivateRooms, player: Player)
	local stay = self._Stays[player]
	if not stay then
		return
	end
	self:_SetStay(player, nil)
	task.spawn(function()
		self:_MoveAsync(player, stay.ReturnTo)
		self:_RemoveIfEmpty(stay.Place)
	end)
end

-- The player is no longer where they were: they died, or left the game.
function Rooms.Forget(self: PrivateRooms, player: Player)
	local stay = self._Stays[player]
	if stay then
		self:_SetStay(player, nil)
		self:_RemoveIfEmpty(stay.Place)
	end
end

-- Forgets a player who left the game for good.
function Rooms.Release(self: PrivateRooms, player: Player)
	self:Forget(player)
	self._Moving[player] = nil
end

return Module

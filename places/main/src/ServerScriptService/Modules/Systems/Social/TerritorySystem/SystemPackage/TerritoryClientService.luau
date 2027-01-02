--!strict

--[[
	What the server shows of each neighborhood, read from attributes on the objects in
	ReplicatedStorage.Territories.
]]

const ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Territory = {
	Id: string,
	Name: string,
	Position: Vector3,
	Center: Vector2,
	HolderId: string,
	HolderName: string,
	Emblem: string,
	Color: string,
	-- In server time.
	LockedUntil: number,
	ChallengerId: string,
	ChallengerName: string,
	Progress: number,
	Status: string,
}

local Module = {}

local listeners = {} :: { () -> () }
local entries = {} :: { Instance }

local function read(entry: Instance): Territory
	local values = entry:GetAttributes() :: any
	values.Id = entry.Name
	return values
end

-- All of them, by name.
function Module:GetAll(): { Territory }
	local list = {}
	for _, entry in entries do
		table.insert(list, read(entry))
	end
	table.sort(list, function(first, second)
		return first.Name < second.Name
	end)
	return list
end

-- Runs when a neighborhood changes hands, and once they are known.
function Module:ObserveHolders(listener: () -> ())
	table.insert(listeners, listener)
	if #entries > 0 then
		listener()
	end
end

local function notify()
	for _, listener in listeners do
		listener()
	end
end

function Module:Start()
	task.spawn(function()
		local folder = ReplicatedStorage:WaitForChild("Territories")
		entries = folder:GetChildren()
		for _, entry in entries do
			for _, name in { "HolderId", "Emblem", "LockedUntil" } do
				entry:GetAttributeChangedSignal(name):Connect(notify)
			end
		end
		notify()
	end)
end

return Module

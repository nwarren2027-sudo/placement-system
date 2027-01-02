--!strict

--[[
	Where gangs are saved. Players of one gang can be on different servers, so every change
	goes through UpdateAsync, which never loses another server's change. Without access to
	saves, such as in Studio, everything is kept in memory instead.
]]

const DataStoreService = game:GetService("DataStoreService")
const MessagingService = game:GetService("MessagingService")

const TRIES, RETRY_SECONDS = 3, 2
const TOPIC = "GangChanged"

local Module = {}

local store = nil :: DataStore?
local memory = {} :: { [string]: any }
local isOpen = false

-- Without a name, or a store that can be reached, gangs only live as long as the server.
function Module.openAsync(name: string, isPersistent: boolean)
	if isPersistent then
		store = DataStoreService:GetDataStore(name)
	end
	isOpen = true
end

function Module.isOpen(): boolean
	return isOpen
end

-- Returns whether it worked. Every call here can fail when Roblox's servers are busy.
local function tryAsync(run: () -> ...any): boolean
	for try = 1, TRIES do
		local isDone, problem = pcall(run)
		if isDone then
			return true
		end
		warn(`[Gang] The save service didn't answer: {problem}`)
		if try < TRIES then
			task.wait(RETRY_SECONDS * try)
		end
	end
	return false
end

function Module.readAsync(key: string): (boolean, any)
	local target = store
	if not target then
		return true, memory[key]
	end
	local value = nil
	local options = Instance.new("DataStoreGetOptions")
	options.UseCache = false
	local isDone = tryAsync(function()
		value = target:GetAsync(key, options)
	end)
	return isDone, value
end

--[[
	change gets the saved value and returns the new one, or nil to leave it. It can run more
	than once. Returns false when the service can't be reached, and then the change may or
	may not have been saved.
]]
function Module.updateAsync(key: string, change: (old: any) -> any): boolean
	local target = store
	if not target then
		local new = change(memory[key])
		if new ~= nil then
			memory[key] = new
		end
		return true
	end
	return tryAsync(function()
		target:UpdateAsync(key, function(old)
			return change(old)
		end)
	end)
end

function Module.removeAsync(key: string)
	local target = store
	if target then
		tryAsync(function()
			target:RemoveAsync(key)
		end)
	else
		memory[key] = nil
	end
end

-- Tells the other servers. They also look by themselves now and then, so a lost one is fine.
function Module.announceAsync(gangId: string)
	if store then
		pcall(function()
			MessagingService:PublishAsync(TOPIC, { Id = gangId, From = game.JobId })
		end)
	end
end

function Module.observeAsync(onChanged: (gangId: string) -> ())
	if store then
		tryAsync(function()
			MessagingService:SubscribeAsync(TOPIC, function(message)
				if message.Data.From ~= game.JobId then
					onChanged(message.Data.Id)
				end
			end)
		end)
	end
end

return Module

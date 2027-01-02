--!strict

const Players = game:GetService("Players")
const ServerScriptService = game:GetService("ServerScriptService")

-- Untyped, because the analyzer would follow a string require and report the package's own errors.
const ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore :: any) :: any

export type Failure = "Unavailable" | "TooNew" | "BadMigration"
type Data = { [string]: any }
export type Config = {
	StoreName: string,
	-- Must hold a number Version, the schema version new profiles are made with.
	Template: Data,
	-- Migrations[n] changes version n data into version n + 1.
	Migrations: { [number]: (data: any) -> () },
	KickMessages: { [Failure]: string },
	SessionEndedMessage: string,
	-- Lets a test act as if the save service were down.
	IsOffline: (() -> boolean)?,
}

-- On the player: true while their profile is loaded and changes to it will be saved.
const LOADED_ATTRIBUTE = "IsDataLoaded"
const SAVE_SOON_SECONDS = 6
const SAVE_TIMEOUT_SECONDS = 15

local Module = {}

local config = nil :: Config?
local store = nil :: any
local profiles = {} :: { [Player]: any }
local waitingSaves = {} :: { [Player]: boolean? }
local loadedListeners = {} :: { (player: Player, data: any) -> () }

local function deepCopy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

-- Works on a copy, so a migration that fails halfway leaves the saved data as it was.
local function migrate(saved: Data, settings: Config): (Data?, Failure?)
	local latest = settings.Template.Version
	local version = saved.Version or 1
	if version > latest then
		return nil, "TooNew"
	end
	local data = deepCopy(saved)
	for from = version, latest - 1 do
		local step = settings.Migrations[from]
		-- Any error in a migration means this profile can't be trusted to the new code.
		local isDone, problem = pcall(function()
			step(data)
		end)
		if not isDone then
			warn(`[Data] migration from version {from} failed: {problem}`)
			return nil, "BadMigration"
		end
		data.Version = from + 1
	end
	return data, nil
end

--[[
	Sets what the game saves. Call once, before any player's profile loads.
]]
function Module:Configure(newConfig: Config)
	config = newConfig
	store = ProfileStore.New(newConfig.StoreName, newConfig.Template)
end

--[[
	Loads the player's profile and holds its session lock, so no other server can
	change it until Release. Returns false when it could not load. The player is
	then kicked, because playing on blank data could overwrite their real save.
]]
function Module:LoadAsync(player: Player): boolean
	if not config then
		error("DataServerService:Configure must be called before a profile loads")
	end
	local settings = config
	local function refuse(reason: Failure): boolean
		player:Kick(settings.KickMessages[reason])
		return false
	end

	if settings.IsOffline and settings.IsOffline() then
		return refuse("Unavailable")
	end
	-- ProfileStore retries by itself, and returns nil once it gives up.
	local profile = store:StartSessionAsync(tostring(player.UserId), {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if not profile then
		return refuse("Unavailable")
	end
	if player.Parent ~= Players then
		profile:EndSession()
		return false
	end

	local data, problem = migrate(profile.Data, settings)
	if not data then
		profile:EndSession()
		return refuse(problem :: Failure)
	end
	profile.Data = data
	profile:Reconcile()
	profile:AddUserId(player.UserId)
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:SetAttribute(LOADED_ATTRIBUTE, nil)
		player:Kick(settings.SessionEndedMessage)
	end)
	profiles[player] = profile
	player:SetAttribute(LOADED_ATTRIBUTE, true)
	for _, listener in loadedListeners do
		task.spawn(listener, player, profile.Data)
	end
	return true
end

--[[
	The player's live data, or nil when it isn't loaded or can no longer be saved.
	Change it in place. Read it again after any yield instead of keeping it, since
	the session can end in between.
]]
function Module:GetData(player: Player): any
	local profile = profiles[player]
	if profile and profile:IsActive() then
		return profile.Data
	end
	return nil
end

--[[
	Runs the listener for every player whose profile loads, and right away for
	those already loaded.
]]
function Module:ObserveLoaded(listener: (player: Player, data: any) -> ())
	table.insert(loadedListeners, listener)
	for player, profile in profiles do
		task.spawn(listener, player, profile.Data)
	end
end

--[[
	Starts a save now instead of waiting for the next autosave. Returns false when
	the player has no profile to save.
]]
function Module:RequestSave(player: Player): boolean
	local profile = profiles[player]
	if not profile or not profile:IsActive() then
		return false
	end
	profile:Save()
	return true
end

--[[
	Saves now, and returns whether the save got through. Use it before a change to
	something saved elsewhere that the player's own save has to know about first.
]]
function Module:SaveAsync(player: Player): boolean
	local profile = profiles[player]
	if not profile or not profile:IsActive() then
		return false
	end
	local isSaved = false
	local connection = profile.OnAfterSave:Connect(function()
		isSaved = true
	end)
	profile:Save()
	local deadline = os.clock() + SAVE_TIMEOUT_SECONDS
	while not isSaved and os.clock() < deadline and profile:IsActive() do
		task.wait()
	end
	connection:Disconnect()
	return isSaved
end

--[[
	Saves within a few seconds, once however often it is called. Call it for both
	players after something passes between them: their saves are separate, so a server
	crash between the two could keep only one side.
]]
function Module:SaveSoon(player: Player)
	if waitingSaves[player] then
		return
	end
	waitingSaves[player] = true
	task.delay(SAVE_SOON_SECONDS, function()
		waitingSaves[player] = nil
		Module:RequestSave(player)
	end)
end

--[[
	Saves the player's profile for the last time and gives up its session lock.
]]
function Module:Release(player: Player)
	local profile = profiles[player]
	if profile then
		profile:EndSession()
	end
end

--[[
	Whether saves reach Roblox. False in Studio without API access, where they are
	forgotten when the playtest stops.
]]
function Module:IsPersistent(): boolean
	return ProfileStore.DataStoreState == "Access"
end

function Module:Start()
	ProfileStore.OnError:Connect(function(message, storeName, key)
		warn(`[Data] {storeName} {key}: {message}`)
	end)
	Players.PlayerRemoving:Connect(function(player)
		Module:Release(player)
	end)
	local function onPlayerAdded(player: Player)
		Module:LoadAsync(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return Module

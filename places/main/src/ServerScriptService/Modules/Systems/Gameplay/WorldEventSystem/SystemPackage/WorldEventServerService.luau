--!strict

--[[
	Now and then, something goes on in the city. Only one thing at a time. While it does, a
	folder in ReplicatedStorage tells every client about it.
]]

const ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Details = {
	Title: string,
	Icon: string,
	Text: string,
	Seconds: number,
	-- Where it is, for the map.
	Place: string?,
	Position: Vector3?,
}
export type Event = {
	-- Sets it up, or returns nil when this isn't the time for it.
	Begin: () -> Details?,
	End: () -> (),
}
export type Config = {
	Events: { [string]: Event },
	Announce: (message: string) -> (),
}

const FOLDER_NAME = "CityEvent"
const FIRST_SECONDS = 240
const GAP_SECONDS = NumberRange.new(420, 660)
const RETRY_SECONDS = 30

local Module = {}

Module.FolderName = FOLDER_NAME

local config = nil :: Config?
local random = Random.new()
local current = nil :: { Id: string, Folder: Folder }?
local lastId = ""

function Module:Configure(newConfig: Config)
	config = newConfig
end

-- The id of what is going on, if anything is.
function Module:GetCurrent(): string?
	return current and current.Id
end

-- Ends what is going on. The message says why.
function Module:Finish(message: string)
	local ended = current
	if not ended or not config then
		return
	end
	current = nil
	ended.Folder:Destroy()
	config.Events[ended.Id].End()
	config.Announce(message)
end

-- Starts an event, unless another one is going on. Returns whether it started.
function Module:Begin(id: string): boolean
	local event = config and config.Events[id]
	if not config or not event or current then
		return false
	end
	local details = event.Begin()
	if not details then
		return false
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder:SetAttribute("Id", id)
	folder:SetAttribute("EndsAt", workspace:GetServerTimeNow() + details.Seconds)
	for name, value in details :: any do
		folder:SetAttribute(name, value)
	end
	folder.Parent = ReplicatedStorage
	local started = { Id = id, Folder = folder }
	current, lastId = started, id
	config.Announce(`{details.Icon} {details.Title}: {details.Text}`)
	task.delay(details.Seconds, function()
		if current == started then
			Module:Finish(`{details.Icon} {details.Title} is over.`)
		end
	end)
	return true
end

local function beginAny(): boolean
	local ids = {} :: { string }
	local events: { [string]: Event } = if config then config.Events else {}
	for id in events do
		if id ~= lastId then
			table.insert(ids, id)
		end
	end
	random:Shuffle(ids)
	for _, id in ids do
		if Module:Begin(id) then
			return true
		end
	end
	return false
end

function Module:Start()
	task.spawn(function()
		task.wait(FIRST_SECONDS)
		while true do
			local didBegin = beginAny()
			while current do
				task.wait(1)
			end
			task.wait(
				if didBegin
					then random:NextNumber(GAP_SECONDS.Min, GAP_SECONDS.Max)
					else RETRY_SECONDS
			)
		end
	end)
end

return Module

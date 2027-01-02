--!strict

const GangNetwork = require("./GangNetwork")
const GangRules = require("./GangRules")

type Opened = (page: string, position: Vector3, distance: number) -> ()

local Module = {}

local view: GangRules.View = { Invites = {} }
local listeners = {} :: { () -> () }
local openedListeners = {} :: { Opened }

function Module:GetView(): GangRules.View
	return view
end

function Module:ObserveChanged(listener: () -> ())
	table.insert(listeners, listener)
	listener()
end

-- Runs when the player uses something that has a page of its own.
function Module:ObserveOpened(listener: Opened)
	table.insert(openedListeners, listener)
end

-- Asks the server, which answers with a message and a new view.
function Module:Request(action: string, ...: unknown)
	GangNetwork.Request:FireServer(action, ...)
end

function Module:Init()
	GangNetwork.Changed.OnClientEvent:Connect(function(newView)
		view = newView
		for _, listener in listeners do
			listener()
		end
	end)
	GangNetwork.Opened.OnClientEvent:Connect(function(page, position, distance)
		for _, listener in openedListeners do
			listener(page, position, distance)
		end
	end)
end

return Module

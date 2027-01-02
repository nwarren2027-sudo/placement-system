--!strict

const GangNetwork = require("./GangNetwork")
const GangRules = require("./GangRules")

local Module = {}

local view: GangRules.View = { Invites = {} }
local listeners = {} :: { () -> () }

function Module:GetView(): GangRules.View
	return view
end

function Module:ObserveChanged(listener: () -> ())
	table.insert(listeners, listener)
	listener()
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
end

return Module

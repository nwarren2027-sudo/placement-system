--!strict

const RobberyNetwork = require("./RobberyNetwork")
const RobberyTypes = require("./RobberyTypes")

local Module = {}

-- Asks to rob the place the player is at, or to start with the crew they lead.
function Module:Begin()
	RobberyNetwork.Request:FireServer("Start")
end

-- Runs with what has been taken so far.
function Module:Stop()
	RobberyNetwork.Request:FireServer("Stop")
end

function Module:Press(shape: number)
	RobberyNetwork.Request:FireServer("Press", shape)
end

-- Runs the listener with each change, and with nil once the robbery is over.
function Module:ObserveChanged(listener: (view: RobberyTypes.View?) -> ())
	RobberyNetwork.Changed.OnClientEvent:Connect(listener)
end

return Module

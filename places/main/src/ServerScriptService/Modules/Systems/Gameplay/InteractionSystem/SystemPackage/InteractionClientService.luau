--!strict

const InteractionNetwork = require("./InteractionNetwork")

local Module = {}

-- Runs the listener for every message the server sends this player.
function Module:ObserveNotice(listener: (message: string) -> ())
	InteractionNetwork.Notice.OnClientEvent:Connect(listener)
end

return Module

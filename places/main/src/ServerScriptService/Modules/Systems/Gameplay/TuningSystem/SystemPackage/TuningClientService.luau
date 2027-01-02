--!strict

const TuningNetwork = require("./TuningNetwork")

local Module = {}

-- Asks the server for work on the car. Nothing changes unless it agrees.
function Module:Request(kind: string, option: string)
	TuningNetwork.Request:FireServer(kind, option)
end

-- Runs the listener when the player opens a service point.
function Module:ObserveOpened(listener: (position: Vector3, distance: number) -> ())
	TuningNetwork.Opened.OnClientEvent:Connect(listener)
end

return Module

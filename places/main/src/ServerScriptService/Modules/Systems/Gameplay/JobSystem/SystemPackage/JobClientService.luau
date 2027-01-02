--!strict

const JobNetwork = require("./JobNetwork")

-- Times are in workspace:GetServerTimeNow().
export type View = {
	JobId: string,
	Pay: number,
	Tip: number?,
	TipUntil: number?,
	LimitUntil: number?,
	Index: number,
	Count: number,
	Kind: "Use" | "Drive" | "Fish",
	Text: string,
	Place: string,
	Position: Vector3,
	Phase: ("Working" | "Waiting" | "Bite")?,
	PhaseUntil: number?,
}

local Module = {}

local view = nil :: View?
local listeners = {} :: { () -> () }

-- What the player is doing at work, or nil when they aren't working.
function Module:GetView(): View?
	return view
end

function Module:ObserveChanged(listener: () -> ())
	table.insert(listeners, listener)
	listener()
end

-- Runs the listener when the player uses a job board.
function Module:ObserveOpened(listener: (position: Vector3) -> ())
	JobNetwork.Opened.OnClientEvent:Connect(listener)
end

-- Asks the server. Nothing starts unless it agrees.
function Module:StartShift(jobId: string)
	JobNetwork.Request:FireServer("Start", jobId)
end

function Module:Quit()
	JobNetwork.Request:FireServer("Quit")
end

function Module:Init()
	JobNetwork.Changed.OnClientEvent:Connect(function(newView)
		view = newView
		for _, listener in listeners do
			listener()
		end
	end)
end

return Module

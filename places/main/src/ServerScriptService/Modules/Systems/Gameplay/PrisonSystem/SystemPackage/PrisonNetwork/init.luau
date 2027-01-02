--!strict

return {
	-- Server to client: how the player's workout stands, or nil once it is over.
	Workout = script:WaitForChild("Workout") :: RemoteEvent,
	-- Client to server: Release, Lift with the time since the last one, or Stop.
	Request = script:WaitForChild("Request") :: RemoteEvent,
}

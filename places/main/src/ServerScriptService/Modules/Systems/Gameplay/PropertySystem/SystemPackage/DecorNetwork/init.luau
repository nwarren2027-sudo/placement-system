--!strict

return {
	-- Server to client: the state of the home of theirs that the player is in, or nil.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	-- Client to server: an action, and what it is for.
	Request = script:WaitForChild("Request") :: RemoteEvent,
}

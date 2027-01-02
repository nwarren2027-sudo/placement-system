--!strict

return {
	-- Server to client: how the player's robbery stands, or nil once it is over.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	-- Client to server: Start, Stop, or Answer with a list of shapes.
	Request = script:WaitForChild("Request") :: RemoteEvent,
}

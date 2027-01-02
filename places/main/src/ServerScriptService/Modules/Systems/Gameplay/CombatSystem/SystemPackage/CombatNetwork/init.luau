--!strict

return {
	-- Client to server, with nothing. The server works out who is hit.
	Swing = script:WaitForChild("Swing") :: RemoteEvent,
	-- Server to clients: the character that swings.
	Swung = script:WaitForChild("Swung") :: RemoteEvent,
	-- Server to clients: the character that was hit, and for how much.
	Struck = script:WaitForChild("Struck") :: RemoteEvent,
}

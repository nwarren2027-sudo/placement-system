--!strict

return {
	-- Server to client: the player's gang, or their invitations while they have none.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	-- Client to server: an action and up to three values for it.
	Request = script:WaitForChild("Request") :: RemoteEvent,
}

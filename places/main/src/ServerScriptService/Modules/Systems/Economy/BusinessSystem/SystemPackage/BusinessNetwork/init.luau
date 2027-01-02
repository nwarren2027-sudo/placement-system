--!strict

return {
	-- Server to client: the player's companies by business, and the ones they work for.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	-- Server to client: the business whose stand was used, where it is, and its reach.
	Opened = script:WaitForChild("Opened") :: RemoteEvent,
	-- Client to server: an action, the business, its owner's id, and what the action needs.
	Request = script:WaitForChild("Request") :: RemoteEvent,
}

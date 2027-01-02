--!strict

return {
	-- Client to server: an action and what it needs.
	Request = script:WaitForChild("Request") :: RemoteEvent,
	-- Server to client: everything the player owns and wears.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	-- Server to client: a store's name, offer, position, and how far it reaches.
	-- Only the name and the new offer after each try to buy.
	Opened = script:WaitForChild("Opened") :: RemoteEvent,
}

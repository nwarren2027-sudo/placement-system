--!strict

return {
	-- Server to client: the deeds the player owns, by property.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	-- Server to client: the property whose door was used, where it is, its reach, and its hosts.
	Opened = script:WaitForChild("Opened") :: RemoteEvent,
	-- Client to server: an action, the property it is for, and a player's id when it needs one.
	Request = script:WaitForChild("Request") :: RemoteEvent,
}

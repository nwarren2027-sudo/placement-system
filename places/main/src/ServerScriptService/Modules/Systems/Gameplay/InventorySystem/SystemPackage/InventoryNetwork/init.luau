--!strict

return {
	-- Client to server: action, item id, amount, and the player to give to.
	Request = script:WaitForChild("Request") :: RemoteEvent,
	-- Server to client: the player's whole inventory, after every change.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	StorageOpened = script:WaitForChild("StorageOpened") :: RemoteEvent,
}

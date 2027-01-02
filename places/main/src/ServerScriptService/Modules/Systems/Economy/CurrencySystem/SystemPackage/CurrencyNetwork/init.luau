--!strict

return {
	-- Client to server: action, amount, and the player to send to.
	Request = script:WaitForChild("Request") :: RemoteEvent,
	-- Server to client: the player's whole account, after every change.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	AtmOpened = script:WaitForChild("AtmOpened") :: RemoteEvent,
}

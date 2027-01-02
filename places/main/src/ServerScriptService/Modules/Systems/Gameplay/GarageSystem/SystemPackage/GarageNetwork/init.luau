--!strict

return {
	-- Server to client: the cars owned, the id of the one that is out, and whether it is locked.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	-- Server to client: where the player's car is.
	Located = script:WaitForChild("Located") :: RemoteEvent,
	-- Server to client: what opened, its name, position, reach, and a dealer's prices.
	Opened = script:WaitForChild("Opened") :: RemoteEvent,
	-- Client to server: an action, and the car it is for.
	Request = script:WaitForChild("Request") :: RemoteEvent,
}

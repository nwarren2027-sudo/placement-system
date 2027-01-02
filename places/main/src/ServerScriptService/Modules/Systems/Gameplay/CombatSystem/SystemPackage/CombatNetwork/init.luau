--!strict

return {
	-- Client to server, with which way the player aims. The server works out who is hit.
	Swing = script:WaitForChild("Swing") :: RemoteEvent,
	-- Server to clients: the character that swings.
	Swung = script:WaitForChild("Swung") :: RemoteEvent,
	-- Server to clients: the character that was hit, for how much, and if armor took it.
	Struck = script:WaitForChild("Struck") :: RemoteEvent,
	-- Server to clients: the character that shot, where the shot ended, and its color.
	Shot = script:WaitForChild("Shot") :: RemoteEvent,
}

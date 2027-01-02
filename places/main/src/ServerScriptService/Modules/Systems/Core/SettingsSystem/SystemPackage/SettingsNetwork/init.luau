--!strict

return {
	-- Client to server: the setting's name and its new option.
	Request = script:WaitForChild("Request") :: RemoteEvent,
	-- Server to client: every option the player has saved, once per join.
	Loaded = script:WaitForChild("Loaded") :: RemoteEvent,
}

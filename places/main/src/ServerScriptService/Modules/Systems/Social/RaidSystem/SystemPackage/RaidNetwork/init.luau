--!strict

return {
	-- Server to client: the rival gangs here, as a list of RaidRules.Rival.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	-- Client to server: "List", or "Start" and the id of the gang to raid.
	Request = script:WaitForChild("Request") :: RemoteEvent,
}

--!strict

return {
	-- Server to client: the shift the player is on, or nil when they have none.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	-- Server to client: where the job board the player used is.
	Opened = script:WaitForChild("Opened") :: RemoteEvent,
	-- Client to server: an action, and the job it is for when it needs one.
	Request = script:WaitForChild("Request") :: RemoteEvent,
}

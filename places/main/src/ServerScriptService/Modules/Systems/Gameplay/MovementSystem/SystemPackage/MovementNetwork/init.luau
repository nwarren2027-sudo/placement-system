--!strict

return {
	-- Client to server, with a boolean.
	SetCrouching = script:WaitForChild("SetCrouching") :: RemoteEvent,
	-- On each character, set by the server, so every client can pose them.
	CrouchingAttribute = "IsCrouching",
}

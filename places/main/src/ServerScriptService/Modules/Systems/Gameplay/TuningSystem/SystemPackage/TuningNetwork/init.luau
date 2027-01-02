--!strict

return {
	-- Server to client: where the service point is, and how far it reaches.
	Opened = script:WaitForChild("Opened") :: RemoteEvent,
	-- Client to server: a kind of work and the option chosen.
	Request = script:WaitForChild("Request") :: RemoteEvent,
}

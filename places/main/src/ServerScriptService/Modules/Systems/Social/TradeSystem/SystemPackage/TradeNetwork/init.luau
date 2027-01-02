--!strict

return {
	-- Server to client: a player who wants to trade.
	Asked = script:WaitForChild("Asked") :: RemoteEvent,
	-- Server to client: the trade as this player sees it, or nil when it is over.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	-- Client to server: an action and what it needs.
	Request = script:WaitForChild("Request") :: RemoteEvent,
}

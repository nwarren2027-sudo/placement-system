--!strict

return {
	-- Client to server: an item, how many, and the price of one that the player saw.
	Buy = script:WaitForChild("Buy") :: RemoteEvent,
	-- Server to client: shop name, offer, position, and how far the shop reaches.
	Opened = script:WaitForChild("Opened") :: RemoteEvent,
	-- Server to client: the open shop's new offer, or nil when it sells nothing now.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
}

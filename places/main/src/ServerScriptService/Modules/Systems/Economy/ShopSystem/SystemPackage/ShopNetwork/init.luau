--!strict

return {
	-- Client to server: the item to buy one of.
	Buy = script:WaitForChild("Buy") :: RemoteEvent,
	-- Server to client: shop name, prices by item, position, and how far the shop reaches.
	Opened = script:WaitForChild("Opened") :: RemoteEvent,
}

--!strict

return {
	-- Server to client: what a contact shows, where they are, and how far they deal.
	Opened = script:WaitForChild("Opened") :: RemoteEvent,
	-- Server to client: what the contact shows after something changed.
	Changed = script:WaitForChild("Changed") :: RemoteEvent,
	-- Client to server: Buy or Sell, an item, how many, and the price seen. Or Pickup.
	Request = script:WaitForChild("Request") :: RemoteEvent,
}

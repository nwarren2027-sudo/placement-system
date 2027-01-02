--!strict

-- Left is how many more the contact deals in until prices change.
export type Row = { Id: string, Price: number, Left: number }
-- What a player sees at a contact. Times are in os.time().
export type View = {
	ContactId: string,
	-- From 0 to 100.
	Heat: number,
	-- The chance that a sale goes wrong, from 0 to 1.
	Risk: number,
	NewPricesAt: number,
	NextPickupAt: number,
	Selling: { Row },
	Buying: { Row },
}

return {}

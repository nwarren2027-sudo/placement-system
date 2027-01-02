--!strict

-- Left is how many the shop can sell, or nil when it never runs out.
export type Goods = { Price: number, Left: number? }
export type Offer = {
	Goods: { [string]: Goods? },
	-- The player whose stock this is. Missing for shops that no player runs.
	Seller: string?,
	SellerId: number?,
}

local Module = {}

-- The most of one item in one sale.
Module.MaxAmount = 10

return Module

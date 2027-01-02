--!strict

const OpeningHours = require("../SystemPackage/OpeningHours")

-- An hour is a minute of play, so nothing stays closed for more than nine minutes.
const RESTAURANT = { Opens = 6, Closes = 1 }
const STORE = { Opens = 7, Closes = 23 }
const DEALER = { Opens = 7, Closes = 22 }

local Module = {}

-- By the name of the building. Food, drinks, and first aid are always for sale somewhere:
-- stores that aren't listed, such as groceries and gas stations, never close.
Module.Stores = {
	["Big Al's Burgers"] = RESTAURANT,
	["Jade Garden"] = RESTAURANT,
	["La Palma Taqueria"] = RESTAURANT,
	["Lucia's Kitchen"] = RESTAURANT,
	["Mango Tree Kitchen"] = RESTAURANT,
	["Marisco Grill"] = RESTAURANT,
	["The Copper Spoon"] = RESTAURANT,
	["Tony's Slice House"] = RESTAURANT,
	["Coastline Clothing"] = STORE,
	["Harbor Outfitters"] = STORE,
	["Kickflip Sneakers"] = STORE,
	["Maison Rivera"] = STORE,
	["Second Wave Thrift"] = STORE,
	["Thread & Tide"] = STORE,
	["Bayline Motors"] = DEALER,
	["Bluewater Boats"] = DEALER,
} :: { [string]: OpeningHours.Hours? }

-- Barber shops go by many names.
Module.Kinds = { BarberChair = STORE } :: { [string]: OpeningHours.Hours? }

-- What closes with its store.
Module.ClosingKinds =
	{ Register = true, ClothesRack = true, BarberChair = true, Dealer = true } :: {
		[string]: boolean?,
	}

-- For the phone.
Module.Summary = {
	{ Name = "Groceries and gas", Hours = nil },
	{ Name = "Restaurants", Hours = RESTAURANT },
	{ Name = "Clothes and barbers", Hours = STORE },
	{ Name = "Car and boat dealers", Hours = DEALER },
} :: { { Name: string, Hours: OpeningHours.Hours? } }

return Module

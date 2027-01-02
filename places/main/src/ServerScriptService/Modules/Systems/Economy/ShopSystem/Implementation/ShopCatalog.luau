--!strict

type Prices = { [string]: number? }

const GROCERY: Prices =
	{ WaterBottle = 4, Burger = 12, Flashlight = 45, FirstAidKit = 90, Backpack = 250 }
const RESTAURANT: Prices = { WaterBottle = 5, Burger = 10 }

local Module = {}

-- Prices by item, for each building on the map that sells something. Buildings not listed are
-- closed until their own kind of stock exists.
Module.Shops = {
	["Bayside Grocery"] = GROCERY,
	["Corner Stop"] = GROCERY,
	["Fresh Harbor Market"] = GROCERY,
	["Mercado del Sol"] = GROCERY,
	["Palmway Gas"] = GROCERY,
	["Quick Cart"] = GROCERY,
	["Sunray Fuel"] = GROCERY,
	["Sunray Fuel West"] = GROCERY,
	["Sunset Mini Mart"] = GROCERY,
	["Big Al's Burgers"] = RESTAURANT,
	["Jade Garden"] = RESTAURANT,
	["La Palma Taqueria"] = RESTAURANT,
	["Lucia's Kitchen"] = RESTAURANT,
	["Mango Tree Kitchen"] = RESTAURANT,
	["Marisco Grill"] = RESTAURANT,
	Tavern = RESTAURANT,
	["The Copper Spoon"] = RESTAURANT,
	["The Waffle Counter"] = RESTAURANT,
	["Tony's Slice House"] = RESTAURANT,
} :: { [string]: Prices? }

return Module

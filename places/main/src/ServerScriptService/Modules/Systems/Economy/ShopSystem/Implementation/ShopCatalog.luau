--!strict

type Prices = { [string]: number? }

const GROCERY: Prices = {
	WaterBottle = 4,
	Cola = 5,
	Watermelon = 6,
	CakeSlice = 9,
	Burger = 12,
	Flashlight = 45,
	FirstAidKit = 90,
	Backpack = 250,
}
const RESTAURANT: Prices = { WaterBottle = 5, Cola = 6, CakeSlice = 8, Burger = 10 }
const PIZZERIA: Prices = { WaterBottle = 5, Cola = 6, PizzaSlice = 8, CakeSlice = 8 }
const CLOTHING: Prices = { Backpack = 220 }

const GEAR: Prices = {
	Skillet = 120,
	Backpack = 240,
	Slugger = 450,
	FloatVest = 600,
	PaintBlaster = 1800,
	StarMallet = 2400,
	GuardVest = 3800,
	RetroZapper = 4500,
}

local Module = {}

-- The usual prices by item, for each building on the map that sells something. Buildings not listed are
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
	["Tony's Slice House"] = PIZZERIA,
	["Coastline Clothing"] = CLOTHING,
	["Harbor Outfitters"] = GEAR,
	["Second Wave Thrift"] = CLOTHING,
} :: { [string]: Prices? }

return Module

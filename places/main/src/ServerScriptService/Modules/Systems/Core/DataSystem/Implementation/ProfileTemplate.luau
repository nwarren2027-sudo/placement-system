--!strict

-- Owned things are maps keyed by their own id, so one profile can't hold the same one twice.
-- Keep every table either a list or string-keyed: a DataStore drops keys from mixed tables.
export type Profile = {
	Version: number,
	Currency: {
		Cash: number,
		Bank: number,
		History: { { Time: number, Text: string, Amount: number } },
	},
	Inventory: {
		Items: { [string]: number },
		Equipped: { [string]: string },
		Storage: { [string]: number },
	},
	Vehicles: {
		Owned: {
			[string]: {
				Model: string,
				-- Ids from TuningCatalog, and upgrade levels. Missing means as new.
				Paint: string?,
				Wheels: string?,
				Rims: string?,
				Glow: string?,
				Engine: number?,
				Brakes: number?,
				Tires: number?,
				Condition: number?,
			},
		},
	},
	Properties: {
		Owned: {
			[string]: {
				AcquiredAt: number,
				-- Missing means locked.
				IsOpen: boolean?,
				-- The user ids of those with a key, and their names.
				Keys: { [string]: string }?,
				-- Missing means as it came. Ids are from DecorCatalog, and places are
				-- from the middle of the home. Turn is in degrees.
				Furniture: {
					[string]: { Kind: string, X: number, Y: number, Z: number, Turn: number },
				}?,
				Styles: { [string]: string }?,
				Upgrades: { [string]: number }?,
			},
		},
		-- How many of each piece of furniture is put away.
		Furniture: { [string]: number },
	},
	-- Ids are from CosmeticCatalog, by slot. Outfits are saved looks by number, as text.
	Cosmetics: {
		Owned: { [string]: boolean },
		Equipped: { [string]: string },
		Outfits: { [string]: { [string]: string } }?,
	},
	Progression: { Level: number, Experience: number },
	-- Transfer is what is on its way to the gang, or from it when below zero.
	Gang: {
		Id: string,
		Transfer: {
			Id: string,
			GangId: string,
			Amount: number,
			Items: { [string]: number }?,
		}?,
	},
	Businesses: {
		Owned: {
			[string]: {
				AcquiredAt: number,
				-- Missing means open.
				IsClosed: boolean?,
				Stock: number,
				Till: number,
				-- Since it was bought.
				Revenue: number,
				Expenses: number,
				Records: { { Time: number, Text: string, Amount: number } },
				-- By user id.
				Staff: { [string]: { Name: string, Role: string } }?,
				Upgrades: { [string]: number }?,
				Deliveries: { { Units: number, ArrivesAt: number, Hauler: number? } }?,
				-- From BusinessRules. Missing means the usual prices.
				PriceLevel: number?,
			},
		},
	},
	-- Times are os.time(). Heat is gone at HeatUntil, and Deals are of one Period only.
	Market: {
		HeatUntil: number,
		NextPickupAt: number,
		Period: number,
		Deals: { [string]: number },
	},
	-- In os.time(), and 0 for never. Belongings are what a prisoner had on, by item id.
	Crime: { NextRobberyAt: number, SentenceEndsAt: number, Belongings: { string }? },
	Settings: { [string]: string },
}

local Module = {}

Module.Template = {
	Version = 1,
	-- Enough for the basics and a week of meals, far short of any car.
	Currency = { Cash = 250, Bank = 1000, History = {} },
	Inventory = { Items = {}, Equipped = {}, Storage = {} },
	Vehicles = { Owned = {} },
	Properties = { Owned = {}, Furniture = {} },
	Cosmetics = { Owned = {}, Equipped = {} },
	Progression = { Level = 1, Experience = 0 },
	Gang = { Id = "" },
	Businesses = { Owned = {} },
	Market = { HeatUntil = 0, NextPickupAt = 0, Period = 0, Deals = {} },
	Crime = { NextRobberyAt = 0, SentenceEndsAt = 0 },
	Settings = {},
} :: Profile

-- Migrations[n] changes a version n profile into version n + 1. New fields need none: a loaded
-- profile gets every missing field from Template. Raise Template.Version with each one added.
Module.Migrations = {} :: { [number]: (data: any) -> () }

return Module

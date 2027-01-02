--!strict

export type Offer = { Cash: number, Items: { [string]: number } }
export type Side = { Offer: Offer, IsReady: boolean, IsConfirmed: boolean }
-- A trade as one of its players sees it.
export type View = {
	OtherName: string,
	-- Goes up with every change to an offer.
	Version: number,
	Mine: Side,
	Theirs: Side,
}

local Module = {}

Module.AskDistance = 14
-- The most different items on one side.
Module.MaxKinds = 6

return Module

--!strict

-- One thing for each part of the body. Each replaces what the player's own avatar has there.
export type Slot = "Hair" | "Hat" | "Face" | "Neck" | "Top" | "Jacket" | "Bottom" | "Shoes"
-- What is worn, as item ids by slot.
export type Look = { [string]: string }
-- Saved with the player. Outfits are looks by number, as text.
export type Wardrobe = {
	Owned: { [string]: boolean },
	Equipped: Look,
	Outfits: { [string]: Look }?,
}

return {
	MaxOutfits = 4,
}

--!strict

export type Color = { Id: string, Color: Color3 }

local Module = {}

Module.Price = 10000
Module.StoreName = "Gangs"
-- The emblem itself is what gets saved, so one taken out of here still shows.
Module.Emblems =
	{ "🌴", "🌊", "⚡", "👑", "🔥", "💎", "🦀", "🐬", "🌙", "⭐", "⚓", "🦈" }
-- Light enough to read over the world, where they color the gang's name.
Module.Colors = {
	{ Id = "Teal", Color = Color3.fromHex("39D6C7") },
	{ Id = "Coral", Color = Color3.fromHex("FF7A6B") },
	{ Id = "Gold", Color = Color3.fromHex("EBCB93") },
	{ Id = "Pink", Color = Color3.fromHex("FF8AD0") },
	{ Id = "Violet", Color = Color3.fromHex("B08CFF") },
	{ Id = "Blue", Color = Color3.fromHex("6FB4FF") },
	{ Id = "Green", Color = Color3.fromHex("7FDD7A") },
	{ Id = "White", Color = Color3.fromHex("F2F5F5") },
} :: { Color }

function Module.getColor(id: string): Color3
	for _, entry in Module.Colors do
		if entry.Id == id then
			return entry.Color
		end
	end
	return Module.Colors[1].Color
end

function Module.isLook(emblem: string, color: string): boolean
	local hasColor = false
	for _, entry in Module.Colors do
		hasColor = hasColor or entry.Id == color
	end
	return hasColor and table.find(Module.Emblems, emblem) ~= nil
end

return Module

--!strict

export type Color = { Id: string, Color: Color3 }
export type Headquarters = {
	Id: string,
	-- The name of its building on the map.
	Name: string,
	Area: string,
	Price: number,
	-- From above, for waypoints.
	Position: Vector2,
}
export type Upgrade = { Id: string, Icon: string, Name: string, Prices: { number } }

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

-- The ids are saved with gangs. Never rename or reuse one.
Module.Headquarters = {
	{
		Id = "Tidewater",
		Name = "Tidewater Salvage",
		Area = "Tidewater Yards",
		Price = 60000,
		Position = Vector2.new(-2533, 910),
	},
	{
		Id = "Courtside",
		Name = "Courtside Boxing Gym",
		Area = "Courtside",
		Price = 80000,
		Position = Vector2.new(-3447, 574),
	},
	{
		Id = "Brickyard",
		Name = "Brickyard Social Club",
		Area = "The Brickyard",
		Price = 100000,
		Position = Vector2.new(-3535, -819),
	},
	{
		Id = "Palmetto",
		Name = "Palmetto Billiards",
		Area = "Palmetto Row",
		Price = 125000,
		Position = Vector2.new(-3058, -458),
	},
	{
		Id = "Mercado",
		Name = "Mercado Ballroom",
		Area = "Old Mercado",
		Price = 150000,
		Position = Vector2.new(-2895, 81),
	},
} :: { Headquarters }
Module.SaleShare = 0.7
-- One price for each level in GangRules.
Module.Upgrades = {
	{ Id = "Stash", Icon = "📦", Name = "Bigger stash", Prices = { 25000, 60000, 150000 } },
	{
		Id = "Crew",
		Icon = "👥",
		Name = "More members",
		Prices = { 30000, 60000, 120000, 200000 },
	},
	{ Id = "Garage", Icon = "🚗", Name = "Garage", Prices = { 40000 } },
} :: { Upgrade }

function Module.getHeadquarters(id: string): Headquarters?
	for _, headquarters in Module.Headquarters do
		if headquarters.Id == id then
			return headquarters
		end
	end
	return nil
end

function Module.getUpgradePrice(id: string, level: number): number?
	for _, upgrade in Module.Upgrades do
		if upgrade.Id == id then
			return upgrade.Prices[level]
		end
	end
	return nil
end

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

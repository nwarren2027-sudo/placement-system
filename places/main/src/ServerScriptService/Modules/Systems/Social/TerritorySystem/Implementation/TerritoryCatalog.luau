--!strict

const GangProgress = require(
	"@game/ServerScriptService/Modules/Systems/Social/GangSystem/SystemPackage/GangProgress"
)

export type Territory = {
	Id: string,
	Name: string,
	-- A place belongs to the neighborhood whose center is nearest.
	Center: Vector2,
	-- Where its flag stands, on open pavement.
	Flag: Vector2,
}

local Module = {}

Module.District = "Southside"
Module.StoreKey = "Territories"
-- For each neighborhood, every TerritoryRules.PaySeconds, to a gang of the first level.
const PAY = 1000
Module.Radius = 15

-- The ids are saved. Never rename or reuse one.
Module.Territories = {
	{
		Id = "Brickyard",
		Name = "The Brickyard",
		Center = Vector2.new(-3620, -520),
		Flag = Vector2.new(-3620, -494),
	},
	{
		Id = "PalmettoRow",
		Name = "Palmetto Row",
		Center = Vector2.new(-2790, -620),
		Flag = Vector2.new(-2790, -607),
	},
	{
		Id = "Courtside",
		Name = "Courtside",
		Center = Vector2.new(-3520, 330),
		Flag = Vector2.new(-3494, 317),
	},
	{
		Id = "OldMercado",
		Name = "Old Mercado",
		Center = Vector2.new(-2860, 180),
		Flag = Vector2.new(-2951, 180),
	},
	{
		Id = "TidewaterYards",
		Name = "Tidewater Yards",
		Center = Vector2.new(-2620, 1080),
		Flag = Vector2.new(-2633, 1080),
	},
} :: { Territory }

function Module.getPay(gangLevel: number): number
	return math.round(PAY * (1 + GangProgress.getRentBonus(gangLevel)))
end

return Module

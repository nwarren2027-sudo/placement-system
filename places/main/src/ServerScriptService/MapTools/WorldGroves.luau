--!strict

--[[
	Plants the open ground that no district uses: groves with clearings on the grass,
	palms behind the beaches, yard goods on bare industrial paving, and lamps, benches,
	and planters on bare plazas.
]]

const WorldLayout = require("./WorldLayout")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldStreetscape = require("./WorldStreetscape")
const WorldTerrain = require("./WorldTerrain")

type Planting = { Trees: { string }, Shrubs: { string }, Chance: number, Scale: NumberRange }

const SEED = 2026
const STEP = 30
const EDGE = 5000
const ROAD_GAP = 9
const COAST_GAP = 32
const MAX_RISE = 5
-- The prison keeps a clear view all around its walls.
const PRISON_CENTER, PRISON_REACH = Vector2.new(2900, -3650), 900

const LAWN: Planting = {
	Trees = {
		"ShadeTree",
		"WildTree",
		"RoyalPalm",
		"SmallShadeTree",
		"StreetTree",
		"CoconutPalm",
		"WildTree",
	},
	Shrubs = { "Shrub", "Fern", "Laurel", "PinkShrub", "Bougainvillea", "YellowFlowers" },
	Chance = 0.72,
	Scale = NumberRange.new(0.9, 1.5),
}
const SHORE: Planting = {
	Trees = { "CoconutPalm", "RoyalPalm", "CoconutPalm" },
	Shrubs = { "Laurel", "Fern", "Shrub" },
	Chance = 0.2,
	Scale = NumberRange.new(0.8, 1.2),
}
const PLANTINGS = {
	[Enum.Material.Grass] = LAWN,
	[Enum.Material.LeafyGrass] = LAWN,
	[Enum.Material.Sand] = SHORE,
} :: { [Enum.Material]: Planting? }
const YARD_GOODS = {
	"CargoCrateLong",
	"Pallet",
	"DumpsterClosed",
	"CargoCrate",
	"StreetBarrel",
}
const PLAZA_GOODS = { "StreetLight", "PlanterLong", "Bench", "StreetLight", "PlanterRound" }

local Module = {}

local function pick(names: { string }, random: Random): string
	return names[random:NextInteger(1, #names)]
end

local function isLevel(field: WorldTerrain.Field, x: number, z: number, height: number): boolean
	const REACH = 8
	for _, step in { Vector2.xAxis, -Vector2.xAxis, Vector2.yAxis, -Vector2.yAxis } do
		local nearby = field.GetHeight(x + step.X * REACH, z + step.Y * REACH)
		if math.abs(nearby - height) > MAX_RISE then
			return false
		end
	end
	return true
end

-- Nothing may grow through a road, or up through a raised one.
local function isClearOfRoads(x: number, z: number, height: number, roads: Instance): boolean
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	overlap.FilterDescendantsInstances = { roads }
	local column = CFrame.new(x, height + 20, z)
	return #workspace:GetPartBoundsInBox(column, Vector3.new(18, 44, 18), overlap) == 0
end

local function plantSpot(
	field: WorldTerrain.Field,
	foot: Vector3,
	planting: Planting,
	random: Random,
	parent: Instance
)
	local scale = random:NextNumber(planting.Scale.Min, planting.Scale.Max)
	WorldPlants.plant(pick(planting.Trees, random), foot, scale, random, parent)
	for _ = 1, random:NextInteger(0, 2) do
		local angle = random:NextNumber(0, 2 * math.pi)
		local reach = random:NextNumber(4, 8)
		local x, z = foot.X + math.cos(angle) * reach, foot.Z + math.sin(angle) * reach
		local spot = Vector3.new(x, field.GetHeight(x, z) - 0.2, z)
		local name = pick(planting.Shrubs, random)
		WorldPlants.plant(name, spot, random:NextNumber(0.8, 1.3), random, parent)
	end
end

--[[
	Run it after every district, since it only uses ground that is still empty.
]]
function Module.buildAsync(field: WorldTerrain.Field, roads: Instance, parent: Instance)
	const CLEAR = Vector3.new(18, 14, 18)
	-- Crates are long, and must not end up across a doorway.
	const YARD_CLEAR = Vector3.new(34, 14, 34)
	local random = Random.new(SEED)
	for column = -EDGE, EDGE, STEP do
		task.wait()
		for row = -EDGE, EDGE, STEP do
			local x = column + random:NextNumber(-11, 11)
			local z = row + random:NextNumber(-11, 11)
			local roll = random:NextNumber()
			local point = Vector2.new(x, z)
			if field.GetCoast(x, z) < COAST_GAP or field.IsMarsh(x, z) then
				continue
			end
			local height, material = field.GetColumn(x, z)
			local isYard = material == Enum.Material.Pavement or material == Enum.Material.Concrete
			local planting = PLANTINGS[material]
			-- Smooth noise leaves open lawns between the groves.
			local isClearing = math.noise(x / 190, z / 190, 0.5) < -0.22
			if
				(not planting and not isYard)
				or roll > (if planting then planting.Chance else 0.4)
				or (planting == LAWN and isClearing and roll > 0.12)
				or field.GetRoad(point) < ROAD_GAP
				or (point - PRISON_CENTER).Magnitude < PRISON_REACH
				or not isLevel(field, x, z, height)
				or not WorldStreetscape.isEmpty(
					Vector3.new(x, height + 8, z),
					if planting then CLEAR else YARD_CLEAR
				)
				or not isClearOfRoads(x, z, height, roads)
			then
				continue
			end
			if planting then
				plantSpot(field, Vector3.new(x, height - 0.3, z), planting, random, parent)
			else
				local isIndustrial = WorldLayout.isInDistrict(point, "IndustrialDistrict")
				local goods = if isIndustrial then YARD_GOODS else PLAZA_GOODS
				local turn = CFrame.Angles(0, random:NextInteger(0, 3) * math.pi / 2, 0)
				WorldProps.place(pick(goods, random), CFrame.new(x, height, z) * turn, parent)
			end
		end
	end
end

return Module

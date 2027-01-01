--!strict

--[[
	The industrial district behind the port: warehouses with truck docks, factories,
	tank farms, container depots, truck parking, and empty units kept for businesses
	and missions. Each lot is a concrete yard with its building at the back.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldCommercial = require("./WorldCommercial")
const WorldInfill = require("./WorldInfill")
const WorldKit = require("./WorldKit")
const WorldLayout = require("./WorldLayout")
const WorldPort = require("./WorldPort")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")
const WorldSites = require("./WorldSites")
const WorldStreetscape = require("./WorldStreetscape")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site
type Use =
	"AbandonedFoundry"
	| "BusinessUnits"
	| "ConcretePlant"
	| "ContainerDepot"
	| "CustomsHouse"
	| "Factory"
	| "TankFarm"
	| "TruckStop"
	| "Warehouse"
type Shell = {
	Name: string,
	Width: number,
	Depth: number,
	X: number,
	Floors: number,
	Garages: number,
	Wall: Color3,
	SignColor: Color3,
	HasSawtooth: boolean?,
}

const DISTRICT = "IndustrialDistrict"
const SEED = 909
const CENTER = Vector2.new(-1350, 2450)
const CUSTOMS_HOUSE = Vector2.new(-441, 2663)
-- These two stand inside the port's fence, where its yard and sheds go.
const FARTHEST_STREET = 260
const PORT_LOTS = { Vector2.new(-367, 2449), Vector2.new(-379, 2938) }

local rgb = Color3.fromRGB

const CONCRETE = rgb(158, 156, 150)
const DARK = rgb(46, 48, 52)
const CREAM = rgb(250, 244, 228)
const YELLOW = rgb(236, 184, 44)
const STEEL = rgb(150, 156, 160)
const WALLS = {
	rgb(172, 170, 162),
	rgb(104, 128, 146),
	rgb(148, 84, 66),
	rgb(188, 172, 140),
	rgb(116, 132, 116),
	rgb(134, 138, 144),
}
const SIGN_COLORS = {
	rgb(34, 70, 112),
	rgb(156, 48, 40),
	rgb(40, 98, 76),
	rgb(196, 112, 34),
	rgb(60, 62, 68),
}

const USES: { Use } = {
	"Warehouse",
	"Factory",
	"ContainerDepot",
	"Warehouse",
	"TankFarm",
	"BusinessUnits",
	"TruckStop",
	"Factory",
	"Warehouse",
	"ConcretePlant",
	"AbandonedFoundry",
}
const NAMES: { [string]: { string } } = {
	AbandonedFoundry = { "Old Keller Foundry", "Marrow Street Works", "Dunmore Cannery" },
	BusinessUnits = { "Dockside Units", "Foundry Row Units", "Causeway Trade Park" },
	ConcretePlant = { "Bayline Ready-Mix", "Harbor Aggregates", "Solmare Cement" },
	ContainerDepot = { "Tidewater Containers", "Gulfstream Box Yard", "Anchor Depot" },
	CustomsHouse = { "Port Authority & Customs" },
	Factory = {
		"Halvorsen Machine Works",
		"Pelican Bottling Co.",
		"Bright Coast Textiles",
		"Meridian Steel",
		"Corsair Marine Parts",
		"Sunline Foods",
		"Vela Glassworks",
	},
	TankFarm = { "Coral Fuel Terminal", "Bay Petroleum Storage", "Sandbar Chemicals" },
	TruckStop = { "Longhaul Truck Park", "Dixon's Truck Stop", "Eighteen Wheels" },
	Warehouse = {
		"Harborline Logistics",
		"Blue Heron Freight",
		"Coastway Distribution",
		"Stackhouse Storage",
		"Mainsail Cold Storage",
		"Portside Fulfillment",
		"Keystone Import Export",
		"Marlin Shipping",
		"Gull & Sons Cartage",
		"Southpoint Supply",
	},
}

local Module = {}

local box = WorldArchitecture.box
local sign = WorldArchitecture.sign

local function put(
	site: Site,
	name: string,
	x: number,
	z: number,
	degrees: number,
	height: number?
): Model
	local spot = CFrame.new(x, (height or 0) + 0.02, z) * CFrame.Angles(0, math.rad(degrees), 0)
	return WorldProps.place(name, site.Frame * spot, site.Model)
end

local function paint(site: Site, center: Vector3, size: Vector3, color: Color3)
	local line = box(site, "YardLine", center, size, color)
	line.CanCollide = false
	line.CastShadow = false
end

-- The whole lot becomes one level yard, with truck-wide ways in from the street.
local function layYard(site: Site, entrances: { number }, surface: WorldArchitecture.Surface)
	const ENTRANCE = 26
	box(
		site,
		"Yard",
		Vector3.yAxis * -site.Base / 2,
		Vector3.new(site.Width, site.Base, site.Depth),
		surface.Color,
		surface.Material
	)
	for _, x in entrances do
		WorldArchitecture.driveway(site, x, ENTRANCE, surface)
	end
end

-- Fences a yard, leaving its one entrance open.
local function fenceYard(site: Site, entrance: number)
	const OPENING = 26
	local x, z = site.Width / 2 - 1, site.Depth / 2 - 1
	local left, right = math.max(entrance - OPENING / 2, -x), entrance + OPENING / 2
	if left > -x + 2 then
		WorldPort.buildFence(site, { Vector3.new(left, 0, -z), Vector3.new(-x, 0, -z) })
	end
	WorldPort.buildFence(site, {
		Vector3.new(-x, 0, -z),
		Vector3.new(-x, 0, z),
		Vector3.new(x, 0, z),
		Vector3.new(x, 0, -z),
		Vector3.new(right, 0, -z),
	})
end

--[[
	A sawtooth roof: a row of slopes, each with a strip of north light.
]]
local function buildSawtooth(site: Site, top: number, color: Color3)
	const TOOTH, HEIGHT = 15, 13
	local depth = site.Depth - 8
	local count = (site.Width - 6) // TOOTH
	for index = 1, count do
		local x = (index - (count + 1) / 2) * TOOTH
		local slope = Instance.new("WedgePart")
		slope.Name = "SawtoothRoof"
		slope.Anchored = true
		slope.Size = Vector3.new(depth, HEIGHT, TOOTH)
		slope.Color = color
		slope.Material = Enum.Material.CorrodedMetal
		slope.CFrame = site.Frame
			* CFrame.new(x, top + HEIGHT / 2, 0)
			* CFrame.Angles(0, math.pi / 2, 0)
		slope.Parent = site.Model
		local pane = Vector3.new(x + TOOTH / 2 + 0.15, top + HEIGHT / 2, 0)
		box(
			site,
			"SawtoothGlass",
			pane,
			Vector3.new(0.3, HEIGHT - 2, depth - 3),
			rgb(168, 196, 204),
			Enum.Material.Glass
		)
	end
end

--[[
	A kit building against the back of the yard, with its doors to the front.
	Returns the building's own site.
]]
local function buildShell(yard: Site, shell: Shell, random: Random): (Site, WorldKit.Built)
	const BACK_MARGIN, LIFT = 3, 0.15
	local site = table.clone(yard)
	site.Width, site.Depth = shell.Width, shell.Depth
	local z = (yard.Depth - shell.Depth) / 2 - BACK_MARGIN
	site.Frame = yard.Frame * CFrame.new(shell.X, LIFT, z)
	box(
		site,
		"RoomFloor",
		Vector3.new(0, -0.5, 0),
		Vector3.new(shell.Width - 1, 1, shell.Depth - 1),
		CONCRETE:Lerp(DARK, 0.2),
		Enum.Material.Concrete
	)
	local built = WorldKit.build(site, {
		Ground = "E",
		Upper = "E",
		Floors = shell.Floors,
		Garages = shell.Garages,
		Look = {
			Wall = shell.Wall,
			Ground = shell.Wall:Lerp(DARK, 0.25),
			Trim = rgb(196, 194, 186),
			Accent = shell.SignColor,
		},
	})
	if shell.HasSawtooth then
		buildSawtooth(site, built.Top, shell.Wall:Lerp(STEEL, 0.6))
	else
		WorldKit.dressRoof(site, built.Top, random)
	end
	if shell.Floors > 0 then
		local width = math.min(shell.Width * 0.6, 48)
		local board = Vector3.new(0, 22, -shell.Depth / 2 - 1.3)
		sign(site, shell.Name, board, Vector2.new(width, 5), shell.SignColor, CREAM)
	else
		local board = Vector3.new(0, 16.4, -shell.Depth / 2 - 1.3)
		sign(site, shell.Name, board, Vector2.new(24, 2.6), shell.SignColor, CREAM)
	end
	for _, side in { -1, 1 } do
		for _, half in { -1, 1 } do
			local x, spot = side * shell.Width / 4, half * shell.Depth / 4
			put(site, "CeilingLight", x, spot, 0, 7.8)
		end
	end
	return site, built
end

-- Rows of pallets along the back, clear of the doors and the trucks inside them.
local function stockRoom(site: Site, random: Random)
	const GOODS = { "CargoCrate", "CargoCrateLong", "BoxSmall", "StreetBarrel", "CargoCrate" }
	const PITCH = 14
	local columns = (site.Width - 10) // PITCH
	for column = 1, columns do
		local x = (column - (columns + 1) / 2) * PITCH
		for row = 0, 1 do
			local z = site.Depth / 2 - 7 - row * 9
			put(site, "Pallet", x, z, 0)
			local name = GOODS[random:NextInteger(1, #GOODS)]
			put(site, name, x, z, random:NextInteger(-10, 10), 1)
		end
	end
	put(site, "Metal Shelf", -site.Width / 2 + 3, 0, -90)
	put(site, "Forklift", site.Width / 2 - 8, 2, random:NextInteger(150, 210))
end

local function dressYard(yard: Site, x: number, back: number, random: Random)
	const CLUTTER = { "StreetBarrel", "Pallet", "CargoCrate", "TrashBagA", "BoxFlat", "PowerBox" }
	local z = yard.Depth / 2 - back
	put(yard, "DumpsterLarge", x, z - 4, 0)
	for index = 1, 3 do
		local name = CLUTTER[random:NextInteger(1, #CLUTTER)]
		put(yard, name, x + (index - 2) * 6, z - 16, random:NextInteger(0, 90))
	end
end

local function getWidth(limit: number): number
	return math.max(limit // 15, 2) * 15
end

-- Some lots have their short side to the street, and need their yard in front.
local function isNarrow(yard: Site): boolean
	return yard.Width < 120
end

-- Tall things down the right side of a narrow yard, clear of the garage behind them.
local function lineSide(yard: Site, names: { string }, buildingDepth: number)
	for index, name in names do
		local z = yard.Depth / 2 - buildingDepth - 44 - (index - 1) * 26
		if z > -yard.Depth / 2 + 12 then
			put(yard, name, yard.Width / 2 - 14, z, 0)
		end
	end
end

type Builder = (site: Site, name: string, index: number, random: Random) -> ()

const ASPHALT: WorldArchitecture.Surface = {
	Color = rgb(84, 86, 88),
	Material = Enum.Material.Asphalt,
}
const SLAB: WorldArchitecture.Surface = { Color = CONCRETE, Material = Enum.Material.Concrete }

local function getEntrances(site: Site): { number }
	return { -site.Width * 0.32, site.Width * 0.32 }
end

-- Trucks backed up to some of a building's docks, noses to the street.
local function dockTrucks(building: Site, built: WorldKit.Built, random: Random)
	const TRUCK_LENGTH = 44
	for index, x in built.GarageXs do
		-- One dock stays free for a delivery.
		if index % 2 == 0 then
			local z = -building.Depth / 2 - TRUCK_LENGTH / 2 - 1.6
			put(building, "SemiTruck", x, z, random:NextNumber(-1, 1))
		end
		for _, side in { -1, 1 } do
			paint(
				building,
				Vector3.new(x + side * 7.2, 0, -building.Depth / 2 - 20),
				Vector3.new(0.5, 0.12, 36),
				YELLOW
			)
		end
	end
end

const BUILDERS: { [string]: Builder } = {
	Warehouse = function(yard: Site, name: string, index: number, random: Random)
		local width = getWidth(yard.Width - 12)
		layYard(yard, getEntrances(yard), SLAB)
		local building, built = buildShell(yard, {
			Name = name,
			Width = width,
			-- Leaves a truck's length in front of the docks.
			Depth = if yard.Depth < 96 then 30 else 45,
			X = 0,
			Floors = 1,
			Garages = (width // 15 - 1) // 2,
			Wall = WALLS[index % #WALLS + 1],
			SignColor = SIGN_COLORS[index % #SIGN_COLORS + 1],
		}, random)
		stockRoom(building, random)
		dockTrucks(building, built, random)
		put(yard, "Forklift", -yard.Width * 0.3, yard.Depth / 2 - 62, 60)
	end,
	Factory = function(yard: Site, name: string, index: number, random: Random)
		local narrow = isNarrow(yard)
		local width = getWidth(yard.Width - if narrow then 12 else 68)
		layYard(yard, { -yard.Width / 2 + if narrow then 20 else 34 }, SLAB)
		local building, built = buildShell(yard, {
			Name = name,
			Width = width,
			Depth = 60,
			X = -(yard.Width - width) / 2 + 3,
			Floors = 1,
			Garages = 1,
			Wall = WALLS[(index + 2) % #WALLS + 1],
			SignColor = SIGN_COLORS[index % #SIGN_COLORS + 1],
			HasSawtooth = true,
		}, random)
		stockRoom(building, random)
		if not narrow then
			dockTrucks(building, built, random)
		end
		local side = yard.Width / 2 - 31
		if narrow then
			lineSide(yard, { "Smokestack", "Silo", "Silo" }, 60)
		elseif index % 2 == 0 then
			put(yard, "ProcessUnit", side, yard.Depth / 2 - 25, 0)
			put(yard, "Smokestack", side + 14, yard.Depth / 2 - 62, 0)
		else
			put(yard, "Smokestack", side - 8, yard.Depth / 2 - 16, 0)
			put(yard, "Silo", side + 16, yard.Depth / 2 - 16, 0)
			put(yard, "Silo", side + 16, yard.Depth / 2 - 42, 0)
			dressYard(yard, side - 10, 6, random)
		end
	end,
	ContainerDepot = function(yard: Site, name: string, index: number, random: Random)
		local entrance = -yard.Width / 2 + 20
		layYard(yard, { entrance }, SLAB)
		fenceYard(yard, entrance)
		buildShell(yard, {
			Name = name,
			Width = 30,
			Depth = 30,
			X = -yard.Width / 2 + 22,
			Floors = 0,
			Garages = 0,
			Wall = WALLS[index % #WALLS + 1],
			SignColor = SIGN_COLORS[index % #SIGN_COLORS + 1],
		}, random)
		local rows = (yard.Depth - 36) // 11.6
		for block = 0, math.max((yard.Width - 100) // 60, 0) do
			local spot = CFrame.new(yard.Width / 2 - 27 - block * 64, 0, 10)
			WorldProps.containerBlock(yard.Frame * spot, rows, 3, random, yard.Model)
		end
		if yard.Width > 130 then
			put(yard, "ReachStacker", -yard.Width / 2 + 54, -6, 200)
		end
	end,
	TankFarm = function(yard: Site, name: string, index: number, random: Random)
		local entrance = -yard.Width / 2 + 20
		layYard(yard, { entrance }, SLAB)
		fenceYard(yard, entrance)
		buildShell(yard, {
			Name = name,
			Width = 30,
			Depth = 30,
			X = -yard.Width / 2 + 17,
			Floors = 0,
			Garages = 0,
			Wall = WALLS[index % #WALLS + 1],
			SignColor = SIGN_COLORS[index % #SIGN_COLORS + 1],
		}, random)
		if isNarrow(yard) then
			for tank = 0, (yard.Depth - 34) // 56 - 1 do
				local z = yard.Depth / 2 - 30 - tank * 56
				put(yard, "StorageTank", yard.Width / 2 - 28, z, tank * 80)
			end
			return
		end
		local tanks = (yard.Width - 48) // 56
		local z = yard.Depth / 2 - 31
		for tank = 0, tanks - 1 do
			put(yard, "StorageTank", yard.Width / 2 - 31 - tank * 56, z, tank * 80)
		end
		-- A low wall in front of the tanks would hold a spill.
		local reach = tanks * 56 + 2
		box(
			yard,
			"SpillWall",
			Vector3.new(yard.Width / 2 - reach / 2 - 2, 1.4, z - 30),
			Vector3.new(reach, 2.8, 1),
			CONCRETE:Lerp(DARK, 0.15),
			Enum.Material.Concrete
		)
		put(yard, "SemiTruck", yard.Width / 2 - 34, -yard.Depth / 2 + 14, 90)
	end,
	TruckStop = function(yard: Site, name: string, index: number, random: Random)
		const STALL = 17
		layYard(yard, getEntrances(yard), ASPHALT)
		buildShell(yard, {
			Name = name,
			Width = 45,
			Depth = 30,
			X = -yard.Width / 2 + 28,
			Floors = 0,
			Garages = 1,
			Wall = WALLS[(index + 3) % #WALLS + 1],
			SignColor = SIGN_COLORS[index % #SIGN_COLORS + 1],
		}, random)
		local stalls = (yard.Width - 60) // STALL
		for stall = 0, stalls do
			local x = yard.Width / 2 - 4 - stall * STALL
			local z = yard.Depth / 2 - 26
			paint(yard, Vector3.new(x, 0.06, z), Vector3.new(0.6, 0.12, 46), CREAM)
			if stall < stalls and random:NextNumber() < 0.6 then
				put(yard, "SemiTruck", x - STALL / 2, z, 0)
			end
		end
		for _, side in { -1, 1 } do
			put(yard, "StreetLight", side * 6, -yard.Depth / 2 + 4, 180)
		end
	end,
	BusinessUnits = function(yard: Site, name: string, index: number, random: Random)
		local width = getWidth(yard.Width - 12)
		layYard(yard, getEntrances(yard), ASPHALT)
		local building, built = buildShell(yard, {
			Name = name,
			Width = width,
			Depth = 45,
			X = 0,
			Floors = 1,
			Garages = (width // 15 - 1) // 2,
			Wall = WALLS[index % #WALLS + 1],
			SignColor = SIGN_COLORS[index % #SIGN_COLORS + 1],
		}, random)
		for unit, x in built.GarageXs do
			local board = Vector3.new(x, 16.4, -building.Depth / 2 - 1.3)
			sign(building, `UNIT {unit}   TO LET`, board, Vector2.new(12, 2), YELLOW, DARK)
		end
		dressYard(yard, -yard.Width / 2 + 12, 56, random)
		put(yard, "Van", 6, -4, 90)
	end,
	ConcretePlant = function(yard: Site, name: string, index: number, random: Random)
		layYard(yard, getEntrances(yard), SLAB)
		buildShell(yard, {
			Name = name,
			Width = 45,
			Depth = 30,
			X = -yard.Width / 2 + 28,
			Floors = 0,
			Garages = 1,
			Wall = WALLS[index % #WALLS + 1],
			SignColor = SIGN_COLORS[index % #SIGN_COLORS + 1],
		}, random)
		local silos = math.min((yard.Width - 60) // 25, 3)
		for silo = 0, silos - 1 do
			put(yard, "Silo", yard.Width / 2 - 14 - silo * 25, yard.Depth / 2 - 14, 0)
		end
		-- A covered belt feeds the silos from the loading hopper.
		local belt =
			box(yard, "Conveyor", Vector3.zero, Vector3.new(4, 3, 62), YELLOW, Enum.Material.Metal)
		local head = Vector3.new(yard.Width / 2 - 14 - (silos // 2) * 25, 52, yard.Depth / 2 - 20)
		local foot = Vector3.new(head.X, 4, head.Z - 40)
		belt.CFrame = yard.Frame * CFrame.lookAt(foot:Lerp(head, 0.5), head)
		put(yard, "DumpsterLarge", foot.X, foot.Z - 3, 0)
		put(yard, "SemiTruck", yard.Width / 2 - 14, -yard.Depth / 2 + 25, 0)
	end,
	AbandonedFoundry = function(yard: Site, name: string, _: number, random: Random)
		local narrow = isNarrow(yard)
		local width = getWidth(yard.Width - if narrow then 12 else 50)
		layYard(yard, { -yard.Width / 2 + if narrow then 20 else 34 }, SLAB)
		local building = buildShell(yard, {
			Name = name,
			Width = width,
			Depth = 60,
			X = -(yard.Width - width) / 2 + 3,
			Floors = 1,
			Garages = 2,
			Wall = rgb(110, 82, 70),
			SignColor = DARK,
			HasSawtooth = true,
		}, random)
		if narrow then
			lineSide(yard, { "Smokestack" }, 60)
		else
			put(yard, "Smokestack", yard.Width / 2 - 18, yard.Depth / 2 - 16, 0)
		end
		-- Cover to move between, and a clear way through from the doors.
		const COVER = { "CargoCrate", "StreetBarrel", "TrashBagB", "CargoCrateLong", "BoxOpenA" }
		for spot = 1, 10 do
			local x = (spot - 5.5) * (width - 14) / 10
			local z = 4 + (spot % 3) * 9
			put(building, COVER[spot % #COVER + 1], x, z, random:NextInteger(0, 90))
		end
		for index = 0, 3 do
			put(
				yard,
				COVER[index + 1],
				yard.Width / 2 - 8 - index * 6,
				-yard.Depth / 2 + 6,
				index * 25
			)
		end
	end,
	CustomsHouse = function(yard: Site, name: string, _: number, random: Random)
		local width = getWidth(yard.Width - 40)
		layYard(yard, { yard.Width / 2 - 20 }, ASPHALT)
		local building = buildShell(yard, {
			Name = name,
			Width = width,
			Depth = 45,
			X = 0,
			Floors = 2,
			Garages = 0,
			Wall = rgb(206, 198, 180),
			SignColor = rgb(28, 58, 92),
		}, random)
		for side = -1, 1, 2 do
			local x = side * width * 0.3
			put(building, "ShopCounter", x, 6, 0)
			put(building, "Study_OfficeChair", x, 9, 0)
			put(building, "WoodBench", x, -8, 180)
			put(building, "CorkBoard", x, building.Depth / 2 - 2, 0, 5)
		end
		put(yard, "UtilityBlack", -yard.Width * 0.3, -yard.Depth / 2 + 16, 0)
		put(yard, "PickupWhite", -yard.Width * 0.3 + 13, -yard.Depth / 2 + 16, 0)
	end,
}
-- What a space is kept for, so later builds can find it.
const RESERVED_FOR: { [string]: string? } = {
	AbandonedFoundry = "Mission",
	BusinessUnits = "Business",
	ContainerDepot = "Mission",
	Factory = "Business",
	Warehouse = "Business",
}

const INFILL: { WorldInfill.Kind } = {
	{
		Name = "ContainerStack",
		Size = Vector2.new(58, 42),
		Build = function(site, random)
			layYard(site, {}, SLAB)
			WorldProps.containerBlock(site.Frame * CFrame.new(-4, 0, 2), 3, 2, random, site.Model)
			put(site, "StreetBarrel", site.Width / 2 - 4, 0, 0)
			put(site, "Pallet", site.Width / 2 - 5, 10, 0)
		end,
	},
	{
		Name = "TrailerPark",
		Size = Vector2.new(56, 52),
		Build = function(site, random)
			layYard(site, {}, ASPHALT)
			for stall = -1, 1 do
				paint(
					site,
					Vector3.new(stall * 17 - 8.5, 0.06, 0),
					Vector3.new(0.6, 0.12, 46),
					CREAM
				)
				if random:NextNumber() < 0.6 then
					put(site, "SemiTruck", stall * 17, 0, 0)
				end
			end
		end,
	},
	{
		Name = "MaterialsYard",
		Size = Vector2.new(44, 34),
		Build = function(site, random)
			const GOODS =
				{ "CargoCrate", "StreetBarrel", "BoxSmall", "CargoCrateLong", "StreetBarrel" }
			layYard(site, {}, SLAB)
			for column = -1, 1 do
				for row = -1, 1 do
					put(site, "Pallet", column * 12, row * 10, 0)
					local name = GOODS[random:NextInteger(1, #GOODS)]
					local turn = random:NextInteger(-15, 15)
					put(site, name, column * 12, row * 10, turn, 1)
				end
			end
			put(site, "Forklift", 18, -2, random:NextInteger(0, 360))
		end,
	},
}

local function takeUse(lot: WorldSites.Lot, index: number): Use
	local position = Vector2.new(lot.Position.X, lot.Position.Z)
	if (position - CUSTOMS_HOUSE).Magnitude < 20 then
		return "CustomsHouse"
	end
	return USES[(index - 1) % #USES + 1] :: Use
end

--[[
	Whether trucks can get from the street to a lot. One without a street in reach, or
	with a neighbor across its driveway, is left to the infill.
]]
local function hasWayIn(site: Site, lot: WorldSites.Lot, lots: { WorldSites.Lot }): boolean
	if site.Gap == 0 then
		return false
	end
	for distance = 0, site.Gap, 10 do
		for _, x in { -0.4, 0, 0.4 } do
			local point = site.Frame * Vector3.new(x * site.Width, 0, -site.Depth / 2 - distance)
			for _, other in lots do
				local reach = (other.Position - point) * Vector3.new(1, 0, 1)
				if other ~= lot and reach.Magnitude < other.Size.X * 0.45 then
					return false
				end
			end
		end
	end
	return true
end

-- The streets between the avenues get lamps, but no trees or benches.
local function lightStreets(network: WorldRoads.Network, parent: Instance)
	const SPACING, CLEARANCE = 9, 24
	for _, road in network.Roads do
		if road.Class ~= "Local" then
			continue
		end
		for index = SPACING, #road.Points - SPACING, SPACING do
			local point = road.Points[index]
			local district = WorldLayout.getDistrictAt(Vector2.new(point.X, point.Z))
			-- The power poles have the other side to themselves.
			local outward = -road.Sides[index]
			local foot = point + outward * (road.Half + 1.6) + Vector3.yAxis * 0.6
			if
				district
				and district.Name == DISTRICT
				and WorldRoads.getClearance(network, road, point) > CLEARANCE + road.Half
				and WorldStreetscape.isFree(foot, 3)
			then
				WorldStreetscape.buildLamp(foot, -outward, parent)
			end
		end
	end
end

local function createFolder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- The truck model has one blue cab, so a wash of color tells a few firms apart.
local function paintTrucks(folder: Instance, random: Random)
	const WASHES = {
		rgb(255, 255, 255),
		rgb(255, 212, 164),
		rgb(222, 232, 214),
		rgb(206, 210, 216),
	}
	for _, truck in folder:GetDescendants() do
		if truck.Name == "SemiTruck" and truck:IsA("Model") then
			local skin = truck:FindFirstChildWhichIsA("SurfaceAppearance", true)
			if skin then
				skin.Color = WASHES[random:NextInteger(1, #WASHES)]
			end
		end
	end
end

--[[
	Replaces the industrial district's plain blocks and the port's landmark blocks.
	Run after the city massing and landmarks are built.
]]
function Module.buildAsync(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	districts: Instance,
	landmarks: Instance,
	parking: Instance
)
	local folder = districts:FindFirstChild(DISTRICT)
	if not folder then
		error("The city massing has no industrial district")
	end
	local random = Random.new(SEED)
	local nameCounts: { [string]: number? } = {}
	local number = 0
	local lots = WorldSites.takeLots(folder, CENTER, 1300)
	for _, lot in lots do
		local position = Vector2.new(lot.Position.X, lot.Position.Z)
		local isPort = false
		for _, taken in PORT_LOTS do
			isPort = isPort or (position - taken).Magnitude < 20
		end
		if isPort then
			continue
		end
		local use = takeUse(lot, number + 1)
		local count = (nameCounts[use] or 0) + 1
		local names = NAMES[use]
		local name = names[(count - 1) % #names + 1]
		local site = WorldSites.createLotSite(field, network, lot, name, FARTHEST_STREET)
		if not hasWayIn(site, lot, lots) then
			site.Model:Destroy()
			continue
		end
		number += 1
		nameCounts[use] = count
		BUILDERS[use](site, name, number, random)
		site.Model:SetAttribute("ReservedFor", RESERVED_FOR[use])
		WorldSites.finish(site, string.format("IND-%03d", number), use, true, folder)
		task.wait()
	end
	WorldPort.build(field, network, landmarks, random, createFolder("Port", folder))
	WorldCommercial.fillParking(parking, DISTRICT, random, WorldProps.cityCar)
	WorldStreetscape.buildPowerLines(network, DISTRICT, createFolder("PowerLines", folder), 4)
	local streetscape = createFolder("Streetscape", folder)
	WorldStreetscape.build(network, DISTRICT, SEED, streetscape, "Arterial")
	lightStreets(network, streetscape)
	WorldInfill.build(field, network, DISTRICT, SEED, createFolder("Infill", folder), {
		AvoidsYards = true,
		Kinds = INFILL,
	})
	paintTrucks(folder, random)
end

return Module

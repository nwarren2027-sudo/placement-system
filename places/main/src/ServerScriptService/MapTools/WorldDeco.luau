--!strict

--[[
	Solmare Beach's own architecture: pastel hotels with fins, rounded towers, and
	stepped rooflines over kit walls, neon clubs, and the Beach Grand Hotel.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldKit = require("./WorldKit")
const WorldMarina = require("./WorldMarina")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldSuburbs = require("./WorldSuburbs")

type Site = WorldArchitecture.Site
type Palette = { Wall: Color3, Accent: Color3 }
export type ClubKind = "Nightclub" | "Bar" | "Theater"

const WHITE = Color3.fromRGB(248, 246, 240)
const CREAM = Color3.fromRGB(250, 240, 220)
const PINK = Color3.fromRGB(244, 170, 184)
const ROSE = Color3.fromRGB(226, 112, 142)
const GOLD = Color3.fromRGB(214, 176, 100)
const DARK = Color3.fromRGB(44, 40, 58)
const TILE = Color3.fromRGB(226, 178, 168)
const MARBLE = Color3.fromRGB(230, 224, 214)
const GLASS = Color3.fromRGB(118, 170, 188)

const PALETTES: { Palette } = {
	{ Wall = Color3.fromRGB(248, 196, 200), Accent = ROSE },
	{ Wall = Color3.fromRGB(188, 232, 220), Accent = Color3.fromRGB(44, 158, 152) },
	{ Wall = Color3.fromRGB(252, 234, 184), Accent = Color3.fromRGB(240, 150, 92) },
	{ Wall = Color3.fromRGB(190, 220, 242), Accent = Color3.fromRGB(70, 128, 196) },
	{ Wall = Color3.fromRGB(252, 214, 188), Accent = Color3.fromRGB(232, 116, 96) },
	{ Wall = Color3.fromRGB(222, 208, 240), Accent = Color3.fromRGB(140, 104, 188) },
	{ Wall = Color3.fromRGB(246, 242, 232), Accent = Color3.fromRGB(56, 170, 176) },
}
const NEONS = {
	Color3.fromRGB(255, 72, 164),
	Color3.fromRGB(64, 226, 255),
	Color3.fromRGB(190, 96, 255),
	Color3.fromRGB(255, 168, 62),
	Color3.fromRGB(86, 255, 178),
}

local box = WorldArchitecture.box
local cylinder = WorldArchitecture.cylinder
local sign = WorldArchitecture.sign

local Module = {}

Module.PaletteCount = #PALETTES

local function put(site: Site, name: string, position: Vector3, degrees: number)
	local spot = CFrame.new(position) * CFrame.Angles(0, math.rad(degrees), 0)
	WorldProps.place(name, site.Frame * spot, site.Model)
end

local function neon(site: Site, center: Vector3, size: Vector3, color: Color3)
	local tube = box(site, "Neon", center, size, color, Enum.Material.Neon)
	tube.CanCollide = false
	tube.CastShadow = false
end

local function layFloor(site: Site, color: Color3)
	box(
		site,
		"RoomFloor",
		Vector3.new(0, 0.05, 0),
		Vector3.new(site.Width - 3.6, 0.16, site.Depth - 3.6),
		color,
		Enum.Material.Marble
	)
end

--[[
	The kit's look for one of the pastel color pairs.
]]
function Module.getLook(index: number): WorldKit.Look
	local palette = PALETTES[(index - 1) % #PALETTES + 1]
	return {
		Wall = palette.Wall,
		Ground = WHITE,
		Trim = WHITE,
		Accent = palette.Accent,
		IsStucco = true,
	}
end

-- Upright fins in the middle of the front, with the word HOTEL running down them.
local function addPylon(site: Site, top: number, accent: Color3, word: string)
	const BOTTOM, WIDTH = 15.5, 11
	local front = -site.Depth / 2
	local peak = top + 15
	box(
		site,
		"Pylon",
		Vector3.new(0, (BOTTOM + peak) / 2, front - 1.4),
		Vector3.new(WIDTH, peak - BOTTOM, 3.6),
		accent
	)
	for step, x in { WIDTH / 2, WIDTH / 2 + 2.4 } do
		local reach = peak + 5 - step * 5
		for _, side in { -1, 1 } do
			box(
				site,
				"PylonFin",
				Vector3.new(side * x, (BOTTOM + reach) / 2, front - 2),
				Vector3.new(1.4, reach - BOTTOM, 5.6 - step),
				WHITE
			)
		end
	end
	local letters = {}
	for letter in word:gmatch(".") do
		table.insert(letters, letter)
	end
	local height = math.min(peak - BOTTOM - 4, #word * 5)
	local center = Vector3.new(0, peak - 2 - height / 2, front - 3.5)
	sign(site, table.concat(letters, "\n"), center, Vector2.new(6, height), accent, CREAM)
end

-- A round tower on one front corner, ringed at each floor, with a lantern on top.
local function addCornerTower(site: Site, top: number, wall: Color3, accent: Color3, side: number)
	const DIAMETER = 17
	local foot = Vector3.new(side * (site.Width / 2 - 3), 0, -site.Depth / 2 + 3)
	local up = Vector3.yAxis
	local peak = top + 9
	cylinder(site, "CornerTower", foot + up * peak / 2, peak, DIAMETER, wall)
	for y = 14.4, top, WorldKit.Floor do
		cylinder(site, "TowerRing", foot + up * y, 1, DIAMETER + 2.4, WHITE)
		cylinder(site, "TowerStripe", foot + up * (y + 1.6), 0.7, DIAMETER + 0.8, accent)
		local window = cylinder(site, "TowerGlass", foot + up * (y - 5.6), 6, DIAMETER + 0.3, GLASS)
		window.Material = Enum.Material.Glass
	end
	cylinder(site, "TowerCap", foot + up * (peak + 0.6), 1.2, DIAMETER + 3, WHITE)
	cylinder(site, "Lantern", foot + up * (peak + 4), 6, 9, GLASS, Enum.Material.Glass)
	cylinder(site, "LanternCap", foot + up * (peak + 7.6), 1.4, 11.5, accent)
	cylinder(site, "Finial", foot + up * (peak + 13), 10, 0.8, WHITE)
end

local function addSteppedParapet(site: Site, top: number, wall: Color3, accent: Color3)
	local front = -site.Depth / 2
	for step, share in { 0.72, 0.48, 0.24 } do
		local y = top + 1 + (step - 0.5) * 3.4
		box(
			site,
			"Parapet",
			Vector3.new(0, y, front + 0.6),
			Vector3.new(site.Width * share, 3.4, 2.6 + step * 0.3),
			if step == 2 then WHITE else wall
		)
	end
	for _, x in { -0.3, 0, 0.3 } do
		box(
			site,
			"FacadeStripe",
			Vector3.new(x * site.Width * 0.24, (top + 25) / 2, front - 0.9),
			Vector3.new(1.6, top - 5, 1.6),
			accent
		)
	end
end

-- Thin ledges that shade each row of windows, broken around whatever is in the middle.
local function addEyebrows(site: Site, floors: number, gap: number)
	local front = -site.Depth / 2
	local length = (site.Width - gap) / 2
	for floor = 1, floors do
		for _, side in { -1, 1 } do
			local x = side * (gap + length) / 2
			local y = (floor + 1) * WorldKit.Floor - 1.4
			local ledge = Vector3.new(length + 1, 0.8, 3)
			box(site, "Eyebrow", Vector3.new(x, y, front - 1.2), ledge, WHITE)
		end
	end
end

local function addEntrance(site: Site, name: string, accent: Color3, neonColor: Color3)
	local front = -site.Depth / 2
	const REACH = 9
	local width = math.min(site.Width * 0.5, 30)
	local y = 14
	box(
		site,
		"Canopy",
		Vector3.new(0, y, front - REACH / 2),
		Vector3.new(width - REACH, 1.4, REACH),
		WHITE
	)
	-- Quarter-round ends, which the hotels' other curves echo.
	for _, side in { -1, 1 } do
		local spot = Vector3.new(side * (width - REACH) / 2, y, front)
		cylinder(site, "CanopyEnd", spot, 1.38, REACH * 2, WHITE)
	end
	neon(
		site,
		Vector3.new(0, y - 0.5, front - REACH - 0.1),
		Vector3.new(width - REACH, 0.4, 0.3),
		neonColor
	)
	local board = Vector3.new(0, y + 2.4, front - REACH + 0.6)
	sign(site, name, board, Vector2.new(width - 5, 3.2), accent, CREAM)
end

-- Tables under umbrellas between the front wall and the sidewalk.
local function addTerrace(site: Site)
	local front = -site.Depth / 2
	local depth = math.min(site.Gap - 0.5, 20)
	if depth < 11 then
		return
	end
	box(
		site,
		"Terrace",
		Vector3.new(0, -0.44, front - depth / 2),
		Vector3.new(site.Width, 1, depth),
		TILE,
		Enum.Material.Marble
	)
	for _, side in { -1, 1 } do
		for x = 17, site.Width / 2 - 5, 12 do
			put(site, "UmbrellaTable", Vector3.new(side * x, 0.06, front - depth / 2 - 1), 0)
		end
	end
end

--[[
	An Art Deco hotel. style picks its front: 1 a finned pylon, 2 a round corner
	tower, 3 a stepped parapet. Returns the part of the lot it stands on.
]]
function Module.buildHotel(
	lot: Site,
	name: string,
	floors: number,
	style: number,
	random: Random
): Site
	local site = WorldKit.fitSite(lot, 0)
	WorldArchitecture.grounds(lot)
	local look = Module.getLook(random:NextInteger(1, #PALETTES))
	local built = WorldKit.build(site, {
		Ground = "C",
		Upper = "B",
		Floors = floors,
		Garages = 0,
		Look = look,
		Awning = "AwningA",
	})
	WorldKit.dressRoof(site, built.Top, random)
	layFloor(site, MARBLE)
	WorldMarina.furnishLounge(site, site.Width / 2 - 1.8, site.Depth / 2 - 1.8)
	WorldMarina.lightRoom(site, 7.8)
	addEyebrows(site, floors, if style == 1 then 17 else 0)
	if style == 1 then
		addPylon(site, built.Top, look.Accent, "HOTEL")
	elseif style == 2 then
		local side = if random:NextNumber() < 0.5 then -1 else 1
		addCornerTower(site, built.Top, look.Wall, look.Accent, side)
	else
		addSteppedParapet(site, built.Top, look.Wall, look.Accent)
	end
	local color = NEONS[random:NextInteger(1, #NEONS)]
	addEntrance(site, name, look.Accent, color)
	neon(
		site,
		Vector3.new(0, built.Top - 0.4, -site.Depth / 2 - 0.9),
		Vector3.new(site.Width - 4, 0.4, 0.4),
		color
	)
	addTerrace(site)
	return site
end

--[[
	A low, dark building trimmed in neon, with a dance floor, a bar, or a stage.
]]
function Module.buildClub(lot: Site, name: string, kind: ClubKind, random: Random)
	local site = WorldKit.fitSite(lot, 0)
	WorldArchitecture.grounds(lot)
	local color = NEONS[random:NextInteger(1, #NEONS)]
	local second = NEONS[random:NextInteger(1, #NEONS)]
	local wall = DARK:Lerp(color, 0.14)
	local floors = if kind == "Bar" then 1 else 2
	local built = WorldKit.build(site, {
		Ground = "C",
		Upper = "E",
		Floors = floors,
		Garages = 0,
		Look = { Wall = wall, Ground = wall, Trim = DARK, Accent = second },
	})
	WorldKit.dressRoof(site, built.Top, random)
	layFloor(site, DARK)

	local front, top = -site.Depth / 2 - 1, built.Top
	for _, side in { -1, 1 } do
		for index, x in { 0.48, 0.44, 0.4 } do
			local height = top - 17 - index * 3
			neon(
				site,
				Vector3.new(side * x * site.Width, 17 + height / 2, front),
				Vector3.new(0.5, height, 0.5),
				if index == 2 then second else color
			)
		end
	end
	neon(site, Vector3.new(0, top + 0.6, front), Vector3.new(site.Width, 0.5, 0.5), color)
	const REACH = 8
	box(
		site,
		"Marquee",
		Vector3.new(0, 15.4, front - REACH / 2),
		Vector3.new(site.Width * 0.6, 3, REACH),
		DARK
	)
	for index, y in { 13.9, 16.9 } do
		neon(
			site,
			Vector3.new(0, y, front - REACH),
			Vector3.new(site.Width * 0.6, 0.35, 0.35),
			if index == 1 then color else second
		)
	end
	local tagline = if kind == "Theater"
		then "Tonight: Live on Stage"
		elseif kind == "Bar" then "Cocktails  -  Live Music"
		else "Dancing Until Dawn"
	local line = Vector3.new(0, 15.4, front - REACH - 0.1)
	sign(site, tagline, line, Vector2.new(site.Width * 0.56, 2.2), CREAM, DARK)
	local board = Vector3.new(0, top * 0.5 + 9, front - 0.4)
	sign(site, name, board, Vector2.new(site.Width * 0.66, 6), DARK, color)

	local x, z = site.Width / 2 - 1.8, site.Depth / 2 - 1.8
	for index = -2, 2 do
		put(site, "ShopCounter", Vector3.new(-x + 3, 0.12, index * 5), -90)
		put(site, "Kitchen_BarStool", Vector3.new(-x + 6.4, 0.12, index * 5), 90)
	end
	for _, spot in { -z + 9, 0, z - 9 } do
		put(site, "Couch_Double", Vector3.new(x - 3, 0.12, spot), 90)
	end
	if kind == "Nightclub" then
		const TILE_SIZE = 5
		for row = -2, 1 do
			for column = -2, 1 do
				local shade = NEONS[(row * 2 + column) % #NEONS + 1]
				local at = Vector3.new((column + 0.5) * TILE_SIZE, 0.2, (row + 0.5) * TILE_SIZE)
				local tile = Vector3.new(TILE_SIZE - 0.2, 0.2, TILE_SIZE - 0.2)
				box(site, "DanceFloor", at, tile, shade:Lerp(DARK, 0.35), Enum.Material.Neon)
			end
		end
	else
		box(
			site,
			"Stage",
			Vector3.new(0, 0.9, z - 5),
			Vector3.new(x * 0.9, 1.8, 10),
			Color3.fromRGB(120, 78, 54),
			Enum.Material.WoodPlanks
		)
		for row = 0, if kind == "Theater" then 2 else 0 do
			for seat = -2, 2 do
				put(site, "CafeChair", Vector3.new(seat * 4, 0.12, z - 15 - row * 5), 180)
			end
		end
	end
	neon(site, Vector3.new(0, 12, z - 0.4), Vector3.new(x, 0.5, 0.5), color)
	neon(site, Vector3.new(0, 10.6, z - 0.4), Vector3.new(x * 0.7, 0.5, 0.5), second)
	WorldMarina.lightRoom(site, 7.8)
end

--[[
	The island's landmark: a stepped tower between two wings, with a drive-up court in
	front and a pool garden behind.
]]
function Module.buildGrandHotel(site: Site, name: string, random: Random)
	const LOBBY, WING_TOP, WING_WIDTH = 22, 106, 72
	local width, depth, front = site.Width, site.Depth, -site.Depth / 2
	WorldArchitecture.grounds(site)
	WorldArchitecture.groundFloor(site, {
		Width = width,
		Depth = depth,
		Height = LOBBY,
		Trim = CREAM,
		IsHollow = true,
	})
	layFloor(site, MARBLE)
	WorldMarina.furnishLounge(site, width / 2 - 3, depth / 2 - 3)
	for _, side in { -1, 1 } do
		local x = side * (width - WING_WIDTH) / 2
		WorldArchitecture.shaft(site, {
			X = x,
			Width = WING_WIDTH,
			Depth = depth - 14,
			Bottom = LOBBY,
			Top = WING_TOP,
			Glass = GLASS,
			Trim = PINK,
			BandHeight = 5,
			FinSpacing = 18,
			FinWidth = 3,
		})
		for y = LOBBY + 13, WING_TOP - 6, 13 do
			local ledge = Vector3.new(x, y + 2.8, 0)
			box(site, "Eyebrow", ledge, Vector3.new(WING_WIDTH + 2, 0.8, depth - 11), WHITE)
		end
		WorldArchitecture.roof(site, Vector3.new(x, WING_TOP, 0), WING_WIDTH, depth - 14, PINK)
		-- Rounded ends finish the wings.
		const END_WIDTH = 50
		local foot = Vector3.new(side * width / 2, 0, 0)
		local middle = foot + Vector3.yAxis * WING_TOP / 2
		cylinder(site, "WingEnd", middle, WING_TOP, END_WIDTH, GLASS, Enum.Material.Glass)
		for y = 1, WING_TOP + 1, 13 do
			local ring = foot + Vector3.yAxis * y
			cylinder(site, "WingRing", ring, 5, END_WIDTH + 1.6, PINK:Lerp(WHITE, 0.35))
			cylinder(site, "WingLedge", ring + Vector3.yAxis * 2.8, 0.8, END_WIDTH + 4, WHITE)
		end
	end
	local bottom = LOBBY
	for _, tier in { { 66, 1, 176 }, { 50, 0.78, 206 }, { 34, 0.56, 228 } } do
		local tierWidth, tierDepth, top = tier[1], depth * tier[2], tier[3]
		WorldArchitecture.shaft(site, {
			Width = tierWidth,
			Depth = tierDepth,
			Bottom = bottom,
			Top = top,
			Glass = GLASS,
			Trim = CREAM,
			BandHeight = 3.4,
			FinSpacing = 11,
			FinWidth = 2.4,
		})
		neon(
			site,
			Vector3.new(0, top + 0.5, 0),
			Vector3.new(tierWidth + 1, 0.8, tierDepth + 1),
			NEONS[1]
		)
		box(
			site,
			"TierTop",
			Vector3.new(0, top + 1.1, 0),
			Vector3.new(tierWidth, 0.8, tierDepth),
			CREAM
		)
		bottom = top
	end
	for _, x in { -9, -3, 3, 9 } do
		local top = if math.abs(x) < 5 then 246 else 218
		box(
			site,
			"TowerFin",
			Vector3.new(x, (LOBBY + top) / 2, front - 1),
			Vector3.new(2.4, top - LOBBY, 5),
			if math.abs(x) < 5 then ROSE else WHITE
		)
	end
	cylinder(site, "Finial", Vector3.new(0, 246, 0), 36, 2, GOLD, Enum.Material.Metal)
	local board = Vector3.new(0, WING_TOP + 8, front - 4)
	sign(site, name, board, Vector2.new(62, 10), ROSE, CREAM)
	sign(site, name, Vector3.new(0, LOBBY - 2, front - 0.3), Vector2.new(60, 3.2), ROSE, CREAM)

	-- The covered drive up to the doors.
	local reach = math.min(site.Gap - 8, 30)
	box(
		site,
		"DropOffRoof",
		Vector3.new(0, 15, front - reach / 2),
		Vector3.new(44, 1.8, reach),
		WHITE
	)
	for _, side in { -1, 1 } do
		local post = Vector3.new(side * 19, 7, front - reach + 3)
		cylinder(site, "DropOffColumn", post, 14, 2.4, GOLD, Enum.Material.Metal)
		put(site, "Fountain", Vector3.new(side * 66, 0, front - site.Gap / 2), 0)
		for x = 36, width / 2 - 6, 15 do
			local foot = site.Frame * Vector3.new(side * x, 0, front - site.Gap + 5)
			WorldPlants.plant("RoyalPalm", foot, 1.2, random, site.Model)
		end
		for x = 36, width / 2 - 10, 14 do
			put(site, "PlanterLong", Vector3.new(side * x, 0, front - 4), 0)
		end
	end

	const GARDEN = 74
	local back = depth / 2
	box(
		site,
		"PoolGarden",
		Vector3.new(0, -site.Base / 2 - 0.1, back + GARDEN / 2),
		Vector3.new(width, site.Base, GARDEN),
		TILE,
		Enum.Material.Marble
	)
	WorldSuburbs.buildPool(site, Vector3.new(0, 0, back + 36), Vector2.new(84, 26))
	put(site, "TikiBar", Vector3.new(-78, -0.1, back + 40), 90)
	for _, side in { -1, 1 } do
		for x = 8, 68, 12 do
			put(site, "Lounger", Vector3.new(side * x, -0.1, back + 62), 180)
		end
		for x = 14, 62, 24 do
			put(site, "BeachUmbrella", Vector3.new(side * x, -0.1, back + 61), 0)
		end
		for z = 8, GARDEN - 6, 16 do
			local foot = site.Frame * Vector3.new(side * (width / 2 - 5), -0.1, back + z)
			WorldPlants.palm(foot, random, site.Model)
			local bed = site.Frame * Vector3.new(side * (width / 2 - 5), -0.1, back + z + 8)
			WorldPlants.plant("PinkShrub", bed, 0.9, random, site.Model)
		end
	end
	-- A way through the lobby to the pool.
	for _, wall in site.Model:GetChildren() do
		if wall:IsA("BasePart") and (wall.Name == "RoomWall" or wall.Name == "SideWall") then
			local spot = site.Frame:PointToObjectSpace(wall.Position)
			if spot.Z < back - 4 then
				continue
			end
			const DOORWAY, DOOR_HEIGHT = 14, 11
			local size = wall.Size
			local side = (size.X - DOORWAY) / 2
			for _, half in { -1, 1 } do
				box(
					site,
					wall.Name,
					Vector3.new(half * (DOORWAY + side) / 2, spot.Y, spot.Z),
					Vector3.new(side, size.Y, size.Z),
					wall.Color,
					wall.Material
				)
			end
			box(
				site,
				wall.Name,
				Vector3.new(0, (DOOR_HEIGHT + size.Y) / 2, spot.Z),
				Vector3.new(DOORWAY, size.Y - DOOR_HEIGHT, size.Z),
				wall.Color,
				wall.Material
			)
			wall:Destroy()
		end
	end
end

return Module

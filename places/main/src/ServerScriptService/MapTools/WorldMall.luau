--!strict

--[[
	The Grand Mall: an entrance hall leading to a skylit concourse that runs the
	building's width, with empty shop units along both sides of it.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")

type Site = WorldArchitecture.Site

const WALL_HEIGHT = 34
const CONCOURSE = 46
const HALL = 44
const UNIT_DEPTH = 62

const WHITE = Color3.fromRGB(240, 238, 232)
const CREAM = Color3.fromRGB(250, 244, 228)
const SAND = Color3.fromRGB(226, 208, 178)
const DARK_METAL = Color3.fromRGB(52, 56, 60)
const TEAL = Color3.fromRGB(34, 120, 126)
const CORAL = Color3.fromRGB(232, 116, 96)
const GLASS = Color3.fromRGB(150, 190, 204)

const UNIT_NAMES = {
	"Luna Fashion",
	"Game Harbor",
	"Sole Society",
	"Sugar Reef Candy",
	"Bright Eyes Optical",
	"Toy Lagoon",
	"Nova Beauty",
	"Page & Anchor Books",
	"Tech Tide",
	"Sweet Swirl",
	"Urban Bloom",
	"Cloud Nine Sleep",
	"Gold Coast Watches",
	"Pet Pier",
	"Fit Republic",
	"Little Sailors Kids",
	"The Card Shop",
	"Bay Leather",
}
const UNIT_COLORS = {
	Color3.fromRGB(48, 78, 126),
	CORAL,
	TEAL,
	Color3.fromRGB(112, 62, 122),
	Color3.fromRGB(196, 142, 48),
	Color3.fromRGB(150, 40, 58),
}

local box = WorldArchitecture.box
local sign = WorldArchitecture.sign

local function glassPane(site: Site, name: string, center: Vector3, size: Vector3): Part
	local pane = box(site, name, center, size, GLASS, Enum.Material.Glass)
	pane.Transparency = 0.5
	pane.Reflectance = 0.1
	return pane
end

local function wall(site: Site, center: Vector3, size: Vector3)
	box(site, "MallWall", center, size, SAND, Enum.Material.Limestone)
end

-- One shop unit's front. inward is 1 when the unit lies toward +Z.
local function buildUnitFront(
	site: Site,
	x: number,
	inward: number,
	width: number,
	name: string,
	color: Color3
)
	const OPENING, WINDOW_TOP = 16, 13
	local z = inward * CONCOURSE / 2
	local glassWidth = (width - OPENING - 2) / 2
	for _, side in { -1, 1 } do
		local paneX = x + side * (OPENING + glassWidth) / 2
		glassPane(
			site,
			"UnitWindow",
			Vector3.new(paneX, WINDOW_TOP / 2, z),
			Vector3.new(glassWidth, WINDOW_TOP, 0.5)
		)
	end
	box(
		site,
		"UnitHeader",
		Vector3.new(x, (WINDOW_TOP + WALL_HEIGHT) / 2, z),
		Vector3.new(width, WALL_HEIGHT - WINDOW_TOP, 1.6),
		WHITE
	)
	local board = Vector2.new(math.min(width * 0.7, 30), 4.4)
	local at = Vector3.new(x, WINDOW_TOP + 4, z - inward * 1.1)
	sign(site, name, at, board, color, CREAM, inward == -1)
	local lamp = box(
		site,
		"UnitLight",
		Vector3.new(x, WALL_HEIGHT - 1.4, inward * (CONCOURSE + UNIT_DEPTH) / 2),
		Vector3.new(width * 0.6, 0.4, UNIT_DEPTH * 0.5),
		Color3.fromRGB(255, 246, 228),
		Enum.Material.Neon
	)
	lamp.CanCollide = false
	lamp.CastShadow = false
end

local function buildUnits(site: Site)
	const TARGET_WIDTH = 50
	local width = site.Width
	local reach = width / 2 - 2
	local used = 0
	for _, inward in { -1, 1 } do
		-- The front row is split by the entrance hall; the back row is whole.
		local runs: { { number } } = if inward == -1
			then { { -reach, -HALL / 2 }, { HALL / 2, reach } }
			else { { -reach, reach } }
		for _, run in runs do
			local from, to = run[1], run[2]
			local count = math.max(math.round((to - from) / TARGET_WIDTH), 1)
			local unitWidth = (to - from) / count
			local back = inward * (CONCOURSE / 2 + UNIT_DEPTH)
			wall(
				site,
				Vector3.new((from + to) / 2, WALL_HEIGHT / 2, back),
				Vector3.new(to - from, WALL_HEIGHT, 2)
			)
			for index = 1, count do
				used += 1
				local x = from + (index - 0.5) * unitWidth
				local name = UNIT_NAMES[(used - 1) % #UNIT_NAMES + 1]
				local color = UNIT_COLORS[(used - 1) % #UNIT_COLORS + 1]
				buildUnitFront(site, x, inward, unitWidth, name, color)
				if index < count then
					local divider = Vector3.new(
						from + index * unitWidth,
						WALL_HEIGHT / 2,
						inward * (CONCOURSE + UNIT_DEPTH) / 2
					)
					wall(site, divider, Vector3.new(1.5, WALL_HEIGHT, UNIT_DEPTH))
				end
			end
		end
	end
end

local function buildShell(site: Site)
	local width, depth = site.Width, site.Depth
	local middle = WALL_HEIGHT / 2
	wall(site, Vector3.new(0, middle, depth / 2 - 1), Vector3.new(width, WALL_HEIGHT, 2))
	for _, side in { -1, 1 } do
		local frontWidth = (width - HALL) / 2
		wall(
			site,
			Vector3.new(side * (HALL + frontWidth) / 2, middle, -depth / 2 + 1),
			Vector3.new(frontWidth, WALL_HEIGHT, 2)
		)
		-- The hall's own walls, back to the front units' rear wall.
		wall(
			site,
			Vector3.new(side * HALL / 2, middle, -(depth + CONCOURSE) / 4),
			Vector3.new(1.5, WALL_HEIGHT, (depth - CONCOURSE) / 2)
		)
		-- Side walls, open where the concourse meets them.
		local sideDepth = (depth - CONCOURSE) / 2
		for _, half in { -1, 1 } do
			wall(
				site,
				Vector3.new(side * (width / 2 - 1), middle, half * (CONCOURSE + sideDepth) / 2),
				Vector3.new(2, WALL_HEIGHT, sideDepth)
			)
		end
		glassPane(
			site,
			"SideGlass",
			Vector3.new(side * (width / 2 - 1), 23, 0),
			Vector3.new(0.6, 22, CONCOURSE)
		)
		box(
			site,
			"SideCanopy",
			Vector3.new(side * (width / 2 + 5), 12.4, 0),
			Vector3.new(12, 1, CONCOURSE * 0.8),
			TEAL
		)
	end

	-- Two roof halves either side of the concourse's skylight.
	local roofDepth = (depth - CONCOURSE) / 2
	for _, half in { -1, 1 } do
		box(
			site,
			"MallRoof",
			Vector3.new(0, WALL_HEIGHT + 1, half * (CONCOURSE + roofDepth) / 2),
			Vector3.new(width + 1, 2, roofDepth),
			WHITE,
			Enum.Material.Concrete
		)
		box(
			site,
			"RoofWall",
			Vector3.new(0, WALL_HEIGHT + 4, half * (depth / 2 - 0.5)),
			Vector3.new(width + 1, 4, 1.4),
			WHITE
		)
		box(
			site,
			"SkylightCurb",
			Vector3.new(0, WALL_HEIGHT + 5, half * CONCOURSE / 2),
			Vector3.new(width, 8, 1.6),
			WHITE
		)
		for index = -2, 2 do
			box(
				site,
				"RoofUnit",
				Vector3.new(index * width / 6, WALL_HEIGHT + 5, half * depth * 0.32),
				Vector3.new(16, 6, 12),
				Color3.fromRGB(165, 168, 170),
				Enum.Material.Metal
			)
		end
	end
	local skylight = glassPane(
		site,
		"Skylight",
		Vector3.new(0, WALL_HEIGHT + 9, 0),
		Vector3.new(width, 0.6, CONCOURSE)
	)
	skylight.CastShadow = false
	for x = -width / 2 + 10, width / 2 - 10, 24 do
		box(
			site,
			"SkylightBeam",
			Vector3.new(x, WALL_HEIGHT + 8.2, 0),
			Vector3.new(1.2, 1.6, CONCOURSE),
			WHITE
		)
	end
end

local function buildFacade(site: Site, height: number)
	const BAY = 26
	local width, depth = site.Width, site.Depth
	local front = -depth / 2
	local bays = math.floor((width - HALL) / 2 / BAY)
	for _, side in { -1, 1 } do
		for index = 1, bays do
			local x = side * (HALL / 2 + (index - 0.5) * BAY + 6)
			local color = UNIT_COLORS[(index - 1) % #UNIT_COLORS + 1]
			local panel = Vector3.new(BAY - 8, 20, 0.8)
			box(site, "FacadePanel", Vector3.new(x, 15, front - 0.2), panel, color:Lerp(SAND, 0.45))
			local name = UNIT_NAMES[(index * 2 + side) % #UNIT_NAMES + 1]
			local at = Vector3.new(x, 20, front - 0.9)
			sign(site, name, at, Vector2.new(BAY - 10, 5), color, CREAM)
			local pier = Vector3.new(x + side * BAY / 2, WALL_HEIGHT / 2 + 2, front - 0.6)
			box(site, "Pier", pier, Vector3.new(3, WALL_HEIGHT + 4, 3), WHITE)
		end
	end

	-- The entrance: a glass front between two towers, with the name across it.
	local portal = WALL_HEIGHT + 16
	for _, side in { -1, 1 } do
		box(
			site,
			"PortalTower",
			Vector3.new(side * (HALL / 2 + 4), portal / 2, front - 1),
			Vector3.new(9, portal, 11),
			TEAL
		)
		box(
			site,
			"PortalFin",
			Vector3.new(side * (HALL / 2 + 4), height / 2, front - 3),
			Vector3.new(2, height, 5),
			CORAL
		)
	end
	glassPane(site, "PortalGlass", Vector3.new(0, 25, front + 1), Vector3.new(HALL, 24, 0.6))
	box(
		site,
		"PortalCanopy",
		Vector3.new(0, 13, front - 5),
		Vector3.new(HALL, 1.4, 14),
		WHITE,
		Enum.Material.Metal
	)
	box(site, "PortalBeam", Vector3.new(0, portal - 6, front - 1), Vector3.new(HALL, 12, 5), WHITE)
	local title = Vector3.new(0, portal - 6, front - 3.8)
	sign(site, "Solmare Grand Mall", title, Vector2.new(HALL - 4, 9), WHITE, TEAL)
end

-- A planted walk around the front and sides, with banners along the side walls.
local function buildSurroundings(site: Site, random: Random)
	const FRONT_WALK, SIDE_WALK, TREE_SPACING = 22, 16, 39
	const PAVING = Color3.fromRGB(200, 192, 178)
	local width, depth = site.Width, site.Depth
	-- A hair lower than the foundation and entrance path it meets.
	local y = -site.Base / 2 - 0.08
	local frontWidth = width + SIDE_WALK * 2
	box(
		site,
		"MallWalk",
		Vector3.new(0, y, -(depth + FRONT_WALK) / 2),
		Vector3.new(frontWidth, site.Base, FRONT_WALK),
		PAVING,
		Enum.Material.Pavement
	)
	for _, side in { -1, 1 } do
		box(
			site,
			"MallWalk",
			Vector3.new(side * (width + SIDE_WALK) / 2, y, 0),
			Vector3.new(SIDE_WALK, site.Base, depth),
			PAVING,
			Enum.Material.Pavement
		)
		for x = HALL / 2 + 26, width / 2, TREE_SPACING do
			local center = Vector3.new(side * x, 0, -depth / 2 - 15)
			WorldArchitecture.planter(site, center, 14, random)
			local foot = site.Frame * (center + Vector3.yAxis * 1.9)
			WorldPlants.palm(foot, random, site.Model)
			WorldArchitecture.bench(site, center + Vector3.new(side * 14, 0, 0))
		end
		for z = CONCOURSE / 2 + 22, depth / 2 - 10, TREE_SPACING do
			for _, half in { -1, 1 } do
				local wallX = side * (width / 2 + 0.6)
				local pier = Vector3.new(wallX, WALL_HEIGHT / 2 + 1, half * (z - TREE_SPACING / 2))
				box(site, "Pier", pier, Vector3.new(3, WALL_HEIGHT + 3, 3), WHITE)
				local color = UNIT_COLORS[random:NextInteger(1, #UNIT_COLORS)]
				local banner = Vector3.new(wallX, 18, half * z)
				box(site, "Banner", banner, Vector3.new(0.6, 20, 12), color, Enum.Material.Fabric)
				local foot = site.Frame * Vector3.new(side * (width / 2 + 9), 0, half * z)
				WorldPlants.plant("SmallShadeTree", foot, 1, random, site.Model)
			end
		end
	end
end

local function buildConcourse(site: Site, random: Random)
	const SPACING = 44
	local width, depth = site.Width, site.Depth
	local floorSize = Vector3.new(width - 4, 0.1, 14)
	local inlay =
		box(site, "FloorInlay", Vector3.yAxis * 0.05, floorSize, TEAL, Enum.Material.Marble)
	inlay.CastShadow = false
	for x = SPACING / 2 + 8, width / 2 - 20, SPACING do
		for _, side in { -1, 1 } do
			local center = Vector3.new(side * x, 0, 0)
			WorldProps.place("PlanterRound", site.Frame * CFrame.new(center), site.Model)
			local foot = site.Frame * (center + Vector3.yAxis * 2.6)
			WorldPlants.plant("CoconutPalm", foot, 0.85, random, site.Model)
			for _, face in { -1, 1 } do
				local turn = CFrame.Angles(0, if face == 1 then math.pi else 0, 0)
				local seat = CFrame.new(center + Vector3.new(0, 0, face * 8)) * turn
				WorldProps.place("Bench", site.Frame * seat, site.Model)
			end
			local kiosk = CFrame.new(center + Vector3.new(SPACING / 2, 0, 0))
			if x + SPACING / 2 < width / 2 - 14 then
				WorldProps.place("Kiosk", site.Frame * kiosk, site.Model)
			end
		end
	end
	-- Food tables where the hall meets the concourse.
	for _, x in { -13, 0, 13 } do
		WorldArchitecture.diningTable(site, Vector3.new(x, 0, 8))
	end
	for z = -depth / 2 + 24, -CONCOURSE / 2 - 12, 30 do
		for _, side in { -1, 1 } do
			local spot = CFrame.new(side * (HALL / 2 - 5), 0, z)
				* CFrame.Angles(0, -side * math.pi / 2, 0)
			WorldProps.place("PlanterLong", site.Frame * spot, site.Model)
		end
	end
	local hallLight = box(
		site,
		"HallLight",
		Vector3.new(0, WALL_HEIGHT - 0.4, -(depth + CONCOURSE) / 4),
		Vector3.new(HALL * 0.5, 0.4, (depth - CONCOURSE) / 2 - 20),
		Color3.fromRGB(255, 246, 228),
		Enum.Material.Neon
	)
	hallLight.CanCollide = false
	hallLight.CastShadow = false
end

local function buildLoading(site: Site)
	local back = site.Depth / 2
	for index = -1.5, 1.5 do
		local x = index * 40
		box(
			site,
			"LoadingDoor",
			Vector3.new(x, 8, back + 0.3),
			Vector3.new(18, 14, 0.8),
			Color3.fromRGB(160, 166, 170),
			Enum.Material.Metal
		)
		box(
			site,
			"LoadingCanopy",
			Vector3.new(x, 16.4, back + 4),
			Vector3.new(22, 0.8, 8),
			DARK_METAL
		)
		local label = Vector3.new(x, 19, back + 0.5)
		sign(site, `Dock {index + 2.5}`, label, Vector2.new(9, 2.4), DARK_METAL, CREAM, true)
	end
end

local Module = {}

function Module.build(site: Site, height: number, random: Random)
	WorldArchitecture.grounds(site, random)
	buildShell(site)
	buildUnits(site)
	buildFacade(site, height)
	buildConcourse(site, random)
	buildLoading(site)
	buildSurroundings(site, random)
end

return Module

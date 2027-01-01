--!strict

--[[
	Prison Island: the walls, towers, yards, and controlled dock around the buildings
	in WorldPrisonHalls. Everything is placed in world X and Z, with Y measured from
	the compound's ground. The layout is made up and follows no real prison.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldHarbor = require("./WorldHarbor")
const WorldPlants = require("./WorldPlants")
const WorldPort = require("./WorldPort")
const WorldPrisonHalls = require("./WorldPrisonHalls")
const WorldProps = require("./WorldProps")
const WorldSeaside = require("./WorldSeaside")
const WorldSites = require("./WorldSites")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site

const SEED = 12
-- The top of the turning circle at the end of the bridge.
const LEVEL = 13.1
const GROUND = LEVEL - 0.5
const LANDMARKS = { "MainCellBlock", "WatchTowerWest", "WatchTowerEast" }

const WALL_HEIGHT = 26
const WALL_THICKNESS = 3
const DOCK_Y = 5

const CONCRETE = Color3.fromRGB(186, 181, 170)
const PALE = Color3.fromRGB(214, 210, 200)
const DARK = Color3.fromRGB(70, 74, 80)
const NAVY = Color3.fromRGB(28, 44, 74)
const STEEL = Color3.fromRGB(128, 132, 134)
const ASPHALT = Color3.fromRGB(72, 74, 78)
const WALK = Color3.fromRGB(176, 172, 164)
const COURT = Color3.fromRGB(150, 92, 72)
const COURT_GREEN = Color3.fromRGB(70, 110, 92)
const WHITE = Color3.fromRGB(240, 240, 236)
const YELLOW = Color3.fromRGB(222, 178, 60)
const GLASS = Color3.fromRGB(120, 150, 162)

-- The outer wall, clockwise from its southwest corner. The corners are cut, and a
-- tower stands on each cut and on the north side.
const CORNERS = {
	Vector3.new(2650, 0, -3370),
	Vector3.new(2590, 0, -3430),
	Vector3.new(2590, 0, -3670),
	Vector3.new(2650, 0, -3730),
	Vector3.new(3150, 0, -3730),
	Vector3.new(3210, 0, -3670),
	Vector3.new(3210, 0, -3430),
	Vector3.new(3150, 0, -3370),
}
const GATE_X1, GATE_X2 = 3075, 3105

local box = WorldArchitecture.box
local cylinder = WorldArchitecture.cylinder
local createSite = WorldPrisonHalls.createSite
local label = WorldPrisonHalls.label
local put = WorldPrisonHalls.put
local gap = WorldPrisonHalls.gap
local window = WorldPrisonHalls.window

local Module = {}

local function createPad(x: number, z1: number, z2: number, halfWidth: number): WorldTerrain.Pad
	local half = (z2 - z1) / 2
	return {
		Frame = CFrame.new(x, GROUND, (z1 + z2) / 2),
		HalfWidth = halfWidth,
		Back = half,
		Front = half,
		Curb = half + 1,
		CurbLevel = GROUND,
		CurbSlope = 0,
	}
end

-- The ground to level before the terrain is written.
Module.Pads = {
	createPad(2900, -3745, -3350, 325),
	createPad(2900, -3350, -3205, 270),
}

-- A slab whose top is at y, which keeps crossing slabs from flickering.
local function pave(
	site: Site,
	x1: number,
	x2: number,
	z1: number,
	z2: number,
	color: Color3,
	y: number?
): Part
	const THICKNESS = 2
	local part = box(
		site,
		"Paving",
		Vector3.new((x1 + x2) / 2, (y or 0) - THICKNESS / 2, (z1 + z2) / 2),
		Vector3.new(x2 - x1, THICKNESS, z2 - z1),
		color,
		if color == ASPHALT then Enum.Material.Asphalt else Enum.Material.Concrete
	)
	return part
end

local function paint(site: Site, x1: number, x2: number, z1: number, z2: number, color: Color3)
	local line = box(
		site,
		"Marking",
		Vector3.new((x1 + x2) / 2, 0.14, (z1 + z2) / 2),
		Vector3.new(x2 - x1, 0.06, z2 - z1),
		color
	)
	line.CanCollide = false
	line.CastShadow = false
end

-- A stretch of the outer wall, with buttresses, a walkway cap, and razor wire.
local function buildWall(site: Site, from: Vector3, to: Vector3)
	const BUTTRESS_GAP, COIL = 30, 17.5
	local length = (to - from).Magnitude
	local frame = site.Frame * CFrame.lookAt(from, to) * CFrame.new(0, 0, -length / 2)
	local function slab(
		name: string,
		size: Vector3,
		offset: Vector3,
		color: Color3,
		material: Enum.Material
	)
		box(site, name, Vector3.zero, size, color, material).CFrame = frame * CFrame.new(offset)
	end
	local concrete = Enum.Material.Concrete
	local foot = 6
	slab(
		"PrisonWall",
		Vector3.new(WALL_THICKNESS, WALL_HEIGHT + foot, length),
		Vector3.new(0, (WALL_HEIGHT - foot) / 2, 0),
		CONCRETE,
		concrete
	)
	slab(
		"WallBase",
		Vector3.new(WALL_THICKNESS + 1.4, 3 + foot, length),
		Vector3.new(0, (3 - foot) / 2, 0),
		DARK,
		concrete
	)
	slab(
		"WallCap",
		Vector3.new(WALL_THICKNESS + 1.6, 1.2, length),
		Vector3.new(0, WALL_HEIGHT + 0.6, 0),
		PALE,
		concrete
	)
	local count = math.max(math.round(length / BUTTRESS_GAP), 1)
	for index = 0, count do
		local along =
			math.clamp(-length / 2 + length * index / count, -length / 2 + 1.5, length / 2 - 1.5)
		slab(
			"Buttress",
			Vector3.new(WALL_THICKNESS + 2.4, WALL_HEIGHT, 3),
			Vector3.new(0, WALL_HEIGHT / 2, along),
			PALE,
			concrete
		)
	end
	local coils = math.max(math.floor(length / COIL), 1)
	for index = 1, coils do
		local along = -length / 2 + (index - 0.5) * length / coils
		local spot = frame
			* CFrame.new(0, WALL_HEIGHT + 1.1, along)
			* CFrame.Angles(0, math.pi / 2, 0)
		WorldProps.place("RazorCoil", spot, site.Model)
	end
end

--[[
	A guard tower on the wall line, climbed by a ladder inside. Its door faces the
	frame's front.
]]
local function buildTower(parent: Instance, spot: CFrame, name: string)
	const SIZE, CAB, FLOOR, CAB_HEIGHT = 14, 22, 36, 10
	local site = createSite(name, 0)
	site.Frame = CFrame.new(0, LEVEL, 0) * spot
	local half = SIZE / 2 - 0.6
	local concrete = Enum.Material.Concrete
	box(site, "TowerFloor", Vector3.new(0, -2.9, 0), Vector3.new(SIZE, 6, SIZE), DARK, concrete)
	local front = -half
	WorldPrisonHalls.wall(
		site,
		Vector3.new(-SIZE / 2, 0, front),
		Vector3.new(SIZE / 2, 0, front),
		FLOOR - 1,
		1.2,
		CONCRETE,
		{ gap(0, 5, 8.6) }
	)
	box(
		site,
		"TowerWall",
		Vector3.new(0, (FLOOR - 1) / 2, half),
		Vector3.new(SIZE, FLOOR - 1, 1.2),
		CONCRETE,
		concrete
	)
	for _, side in { -1, 1 } do
		box(
			site,
			"TowerWall",
			Vector3.new(side * half, (FLOOR - 1) / 2, 0),
			Vector3.new(1.2, FLOOR - 1, SIZE - 2.4),
			CONCRETE,
			concrete
		)
		box(
			site,
			"TowerSlit",
			Vector3.new(side * (half + 0.3), 20, 0),
			Vector3.new(0.8, 14, 2),
			GLASS,
			Enum.Material.Glass
		)
	end
	-- The cab's floor leaves a hatch around the ladder.
	const HATCH = 5
	local ladderZ = half - 2
	local hatchFront = ladderZ + 1.4 - HATCH
	local slab = FLOOR - 0.5
	local deep = CAB / 2 + hatchFront
	box(
		site,
		"CabFloor",
		Vector3.new(0, slab, -CAB / 2 + deep / 2),
		Vector3.new(CAB, 1, deep),
		DARK,
		concrete
	)
	local rear = CAB / 2 - (hatchFront + HATCH)
	box(
		site,
		"CabFloor",
		Vector3.new(0, slab, CAB / 2 - rear / 2),
		Vector3.new(CAB, 1, rear),
		DARK,
		concrete
	)
	for _, side in { -1, 1 } do
		local wide = (CAB - HATCH) / 2
		box(
			site,
			"CabFloor",
			Vector3.new(side * (CAB - wide) / 2, slab, hatchFront + HATCH / 2),
			Vector3.new(wide, 1, HATCH),
			DARK,
			concrete
		)
	end
	local ladder = Instance.new("TrussPart")
	ladder.Name = "Ladder"
	ladder.Anchored = true
	ladder.Size = Vector3.new(2, FLOOR + 2, 2)
	ladder.Color = STEEL
	ladder.Material = Enum.Material.Metal
	ladder.CFrame = site.Frame * CFrame.new(0, (FLOOR + 2) / 2, ladderZ)
	ladder.Parent = site.Model

	for turn = 0, 3 do
		local view = table.clone(site)
		view.Frame = site.Frame * CFrame.Angles(0, turn * math.pi / 2, 0)
		local edge = CAB / 2 - 0.4
		box(
			view,
			"CabWall",
			Vector3.new(0, FLOOR + 1.6, -edge),
			Vector3.new(CAB - 1.6, 3.2, 0.8),
			NAVY,
			Enum.Material.Metal
		)
		local pane = box(
			view,
			"CabGlass",
			Vector3.new(0, FLOOR + 5.8, -edge),
			Vector3.new(CAB - 1.6, 5.2, 0.3),
			GLASS,
			Enum.Material.Glass
		)
		pane.Transparency = 0.75
		box(
			view,
			"CabPost",
			Vector3.new(edge, FLOOR + CAB_HEIGHT / 2, -edge),
			Vector3.new(0.9, CAB_HEIGHT, 0.9),
			DARK,
			Enum.Material.Metal
		)
	end
	box(
		site,
		"CabRoof",
		Vector3.new(0, FLOOR + CAB_HEIGHT + 0.5, 0),
		Vector3.new(CAB + 6, 1, CAB + 6),
		DARK,
		Enum.Material.Metal
	)
	box(
		site,
		"CabRoof",
		Vector3.new(0, FLOOR + CAB_HEIGHT + 1.7, 0),
		Vector3.new(CAB - 4, 1.4, CAB - 4),
		NAVY,
		Enum.Material.Metal
	)
	put(site, "AdminConsole", 0, -6.5, 180, FLOOR)
	WorldPrisonHalls.panelLamp(site, 0, 0, FLOOR + CAB_HEIGHT)
	put(site, "SatDish", 5, 4, 0, FLOOR + CAB_HEIGHT + 2.4)
	-- The searchlight looks over the yard.
	local lamp = cylinder(
		site,
		"Searchlight",
		Vector3.new(0, FLOOR + CAB_HEIGHT + 4.4, -7),
		3,
		3.4,
		WHITE,
		Enum.Material.Neon
	)
	lamp.CFrame = site.Frame
		* CFrame.new(0, FLOOR + CAB_HEIGHT + 4.6, -7)
		* CFrame.Angles(math.rad(-25), 0, 0)
		* CFrame.Angles(0, math.pi / 2, 0)
	lamp.CanCollide = false
	box(
		site,
		"SearchlightPost",
		Vector3.new(0, FLOOR + CAB_HEIGHT + 3, -6),
		Vector3.new(0.6, 2.6, 0.6),
		DARK,
		Enum.Material.Metal
	)
	local beam = Instance.new("SpotLight")
	beam.Face = Enum.NormalId.Right
	beam.Angle = 50
	beam.Range = 60
	beam.Brightness = 2
	beam.Parent = lamp
	site.Model:SetAttribute("ReservedFor", "PrisonGameplay")
	site.Model.Parent = parent
end

local function buildPerimeter(parent: Instance)
	const TOWER_HALF = 7
	local site = createSite("PerimeterWall", LEVEL)
	local towers = {}
	for index, from in CORNERS do
		local to = CORNERS[index % #CORNERS + 1]
		local along = (to - from).Unit
		if index % 2 == 1 or index == 4 then
			-- A cut corner or the long north side: a tower takes the middle of it.
			local middle = from:Lerp(to, 0.5)
			buildWall(site, from, middle - along * TOWER_HALF)
			buildWall(site, middle + along * TOWER_HALF, to)
			table.insert(towers, { Spot = middle, Inward = along:Cross(Vector3.yAxis) })
		elseif index == 8 then
			-- The south side, around the vehicle gate and the front building.
			buildWall(site, from, Vector3.new(GATE_X2 + 2, 0, from.Z))
			buildWall(site, Vector3.new(GATE_X1 - 2, 0, from.Z), Vector3.new(3000, 0, from.Z))
			buildWall(site, Vector3.new(2800, 0, from.Z), to)
		else
			buildWall(site, from, to)
		end
	end
	site.Model.Parent = parent

	for index, tower in towers do
		local toMiddle = Vector3.new(2900, 0, -3550) - tower.Spot
		local inward = if tower.Inward:Dot(toMiddle) > 0 then tower.Inward else -tower.Inward
		buildTower(parent, CFrame.lookAlong(tower.Spot, inward), `GuardTower{index}`)
	end
end

local function buildInnerFence(parent: Instance)
	local site = createSite("InnerFence", LEVEL)
	local function fence(points: { Vector3 })
		WorldPort.buildFence(site, points)
	end
	local function at(x: number, z: number): Vector3
		return Vector3.new(x, 0, z)
	end
	-- A gate stands open at the north, for the patrol road and the middle tower.
	fence({
		at(2800, -3394),
		at(2660, -3394),
		at(2614, -3440),
		at(2614, -3660),
		at(2660, -3706),
		at(2894, -3706),
	})
	fence({
		at(2906, -3706),
		at(3140, -3706),
		at(3186, -3660),
		at(3186, -3465),
		at(3180, -3465),
	})
	-- The vehicle court.
	fence({ at(3000, -3390), at(3036, -3390), at(3036, -3444) })
	fence({ at(3150, -3371), at(3150, -3414) })
	fence({ at(3150, -3428), at(3150, -3444) })
	-- The recreation yard, with ways in from the west path and the cafeteria.
	fence({ at(2622, -3574), at(2712, -3574) })
	fence({ at(2724, -3574), at(2832, -3574), at(2832, -3580) })
	fence({ at(2832, -3590), at(2832, -3706) })
	site.Model.Parent = parent
end

local function buildRoads(parent: Instance)
	local site = createSite("PrisonRoads", LEVEL)
	-- From the bridge, past the front doors, to the vehicle gate.
	pave(site, 2706, GATE_X2, -3305, -3275, ASPHALT)
	pave(site, GATE_X1, GATE_X2, -3372, -3305, ASPHALT)
	pave(site, 3036.5, 3150, -3444, -3372, ASPHALT, -0.02)
	for x = 2724, 3060, 12 do
		if math.abs(x - 2900) > 18 then
			paint(site, x, x + 6, -3290.3, -3289.7, YELLOW)
		end
	end
	for index = 0, 5 do
		local x = 2886 + index * 5
		paint(site, x, x + 2.6, -3304, -3276, WHITE)
	end
	-- Visitor parking, on both sides of the road.
	pave(site, 2744, 2868, -3329, -3305, ASPHALT, -0.02)
	pave(site, 2744, 2868, -3275, -3251, ASPHALT, -0.02)
	for index = 0, 11 do
		local x = 2746 + index * 11
		paint(site, x - 0.25, x + 0.25, -3328, -3308, WHITE)
		paint(site, x - 0.25, x + 0.25, -3272, -3252, WHITE)
	end
	-- The patrol road between the wall and the inner fence.
	pave(site, 2594, 2610, -3668, -3432, ASPHALT, -0.05)
	pave(site, 3190, 3206, -3668, -3424, ASPHALT, -0.05)
	pave(site, 2652, 3148, -3726, -3710, ASPHALT, -0.05)
	pave(site, 2652, 2798, -3390, -3375, ASPHALT, -0.05)
	pave(site, 3150, 3196, -3430, -3412, ASPHALT, -0.05)
	for _, corner in
		{
			{ 2627, -3693, -45 },
			{ 3173, -3693, 45 },
			{ 2627, -3407, 45 },
		}
	do
		local slab = pave(site, 0, 16, 0, 74, ASPHALT, -0.08)
		slab.CFrame = CFrame.new(corner[1], LEVEL - 1.08, corner[2])
			* CFrame.Angles(0, math.rad(corner[3]), 0)
	end
	site.Model.Parent = parent
end

local function buildWalks(parent: Instance)
	local site = createSite("PrisonWalks", LEVEL)
	local function walk(x1: number, x2: number, z1: number, z2: number)
		pave(site, x1, x2, z1, z2, WALK, -0.04)
	end
	walk(2884, 2916, -3275, -3192)
	walk(2800, 3000, -3349, -3329)
	walk(2884, 2916, -3329, -3305)
	walk(2870, 2930, -3329, -3320)
	-- Inside the wall: to the control hall, and along the wings.
	walk(2892, 2908, -3495, -3410)
	walk(2820, 2832, -3484, -3410)
	walk(2710, 3094, -3494, -3484)
	walk(2710, 2722, -3574, -3494)
	walk(3078, 3098, -3590, -3494)
	walk(2770, 2820, -3454, -3444)
	walk(2728, 2742, -3484, -3474)
	walk(3084, 3096, -3486, -3484)
	walk(3000, 3036, -3486, -3394)
	walk(2960, 3098, -3600, -3566)
	walk(2960, 3180, -3640, -3600)
	walk(2836, 2960, -3645, -3633)
	walk(2894, 2906, -3710, -3645)
	walk(2832.5, 2840, -3633, -3574)

	-- Covered walks join the doors used most.
	for _, cover in
		{
			{ 2893, 2907, -3494.8, -3410.5 },
			{ 2706.8, 2725.8, -3535, -3525 },
			{ 3074.2, 3096.8, -3535, -3525 },
		}
	do
		local x1, x2, z1, z2 = cover[1], cover[2], cover[3], cover[4]
		box(
			site,
			"WalkRoof",
			Vector3.new((x1 + x2) / 2, 11.5, (z1 + z2) / 2),
			Vector3.new(x2 - x1, 0.6, z2 - z1),
			NAVY,
			Enum.Material.Metal
		)
		for x = x1 + 0.6, x2, x2 - x1 - 1.2 do
			local count = math.max(math.round((z2 - z1) / 20), 1)
			for index = 0, count do
				local z = z1 + 0.6 + (z2 - z1 - 1.2) * index / count
				box(
					site,
					"WalkPost",
					Vector3.new(x, 5.6, z),
					Vector3.new(0.7, 11.2, 0.7),
					STEEL,
					Enum.Material.Metal
				)
			end
		end
	end
	site.Model.Parent = parent
end

-- The gate across the road where vehicles enter the walls.
local function buildVehicleGate(parent: Instance)
	const HEIGHT = 22
	local site = createSite("VehicleGate", LEVEL)
	for _, x in { GATE_X1 - 1, GATE_X2 + 1 } do
		box(
			site,
			"GatePier",
			Vector3.new(x, HEIGHT / 2 - 2, -3370),
			Vector3.new(5, HEIGHT + 8, 8),
			PALE,
			Enum.Material.Concrete
		)
	end
	box(
		site,
		"GateBeam",
		Vector3.new(3090, HEIGHT, -3370),
		Vector3.new(27, 5, 6),
		NAVY,
		Enum.Material.Metal
	)
	label(
		site,
		"VEHICLE SALLY PORT",
		Vector3.new(3090, HEIGHT, -3366.8),
		Vector2.new(24, 3),
		Vector3.zAxis
	)
	-- Steel gates stand slid open along the inside of the wall.
	for index = 0, 3 do
		local x = if index < 2 then 3058.5 + index * 5.3 else 3116 + (index - 2) * 5.3
		put(site, "CellBars", x, -3376, 0)
	end
	local booth: WorldPrisonHalls.Shell = {
		X1 = 3110,
		X2 = 3124,
		Z1 = -3346,
		Z2 = -3332,
		Height = 10,
		West = {
			Openings = { gap(-3336.5, 5, 8) },
		},
		South = {
			Openings = { window(3117, 8, 3.4, 7.6) },
		},
		North = {
			Openings = { window(3117, 8, 3.4, 7.6) },
		},
		East = {},
	}
	WorldPrisonHalls.shell(site, booth)
	put(site, "Study_OfficeChair", 3118, -3341, 90)
	put(site, "ShopCounter", 3121, -3341, 90)
	WorldPrisonHalls.panelLamp(site, 3117, -3339, 10)
	pave(site, 3105, 3112, -3348, -3330, WALK, -0.03)
	for _, x in { 3078.5, 3101.5 } do
		put(site, "RoadBarrier", x, -3352, 0, 0)
		put(site, "Cone", x, -3346, 0, 0)
	end
	site.Model:SetAttribute("ReservedFor", "PrisonGameplay")
	site.Model.Parent = parent
end

local function buildRecreationYard(parent: Instance)
	local site = createSite("RecreationYard", LEVEL)
	-- Two half courts side by side make one full basketball court.
	pave(site, 2640, 2740, -3694, -3634, COURT, -0.02)
	paint(site, 2642, 2738, -3692.4, -3692, WHITE)
	paint(site, 2642, 2738, -3636, -3635.6, WHITE)
	paint(site, 2642, 2642.4, -3692, -3636, WHITE)
	paint(site, 2737.6, 2738, -3692, -3636, WHITE)
	paint(site, 2689.8, 2690.2, -3692, -3636, WHITE)
	for _, side in { -1, 1 } do
		local base = 2690 + side * 47.6
		local line = base - side * 18
		paint(site, math.min(base, line), math.max(base, line), -3672.2, -3671.8, WHITE)
		paint(site, math.min(base, line), math.max(base, line), -3656.2, -3655.8, WHITE)
		paint(site, line - 0.2, line + 0.2, -3672, -3656, WHITE)
		put(site, "Hoop", 2690 + side * 49, -3664, if side > 0 then 90 else -90, 0)
	end
	for index = 0, 2 do
		put(site, "Bleachers", 2662 + index * 28, -3626, 0, 0)
	end
	-- Weights, under a shade roof.
	pave(site, 2756, 2822, -3694, -3650, COURT_GREEN, -0.02)
	for index = 0, 2 do
		put(site, "BenchPress", 2768 + index * 16, -3682, 0, 0)
		put(site, "ExerciseBench", 2768 + index * 16, -3666, 0, 0)
	end
	box(
		site,
		"ShadeRoof",
		Vector3.new(2789, 13, -3673),
		Vector3.new(58, 0.6, 34),
		NAVY,
		Enum.Material.Metal
	)
	for _, x in { 2762, 2816 } do
		for _, z in { -3688, -3658 } do
			box(
				site,
				"ShadePost",
				Vector3.new(x, 6.4, z),
				Vector3.new(0.9, 12.8, 0.9),
				STEEL,
				Enum.Material.Metal
			)
		end
	end
	pave(site, 2716, 2832, -3600, -3580, WALK, -0.03)
	for _, x in { 2738, 2762, 2786, 2810 } do
		put(site, "PicnicTable", x, -3612, 0, 0)
	end
	put(site, "PayPhones", 2826, -3602, 90, 0)
	put(site, "TrashCan", 2826, -3612, 0, 0)
	put(site, "WoodBench", 2750, -3668, 90, 0)
	label(
		site,
		"Recreation Yard",
		Vector3.new(2770, 10, -3573.6),
		Vector2.new(18, 2),
		Vector3.zAxis
	)
	site.Model:SetAttribute("ReservedFor", "PrisonGameplay")
	site.Model.Parent = parent
end

-- Tall masts with lamps on all sides.
local function buildMast(site: Site, x: number, z: number)
	const HEIGHT = 46
	cylinder(
		site,
		"MastPole",
		Vector3.new(x, HEIGHT / 2, z),
		HEIGHT,
		1.6,
		STEEL,
		Enum.Material.Metal
	)
	box(
		site,
		"MastBase",
		Vector3.new(x, 1, z),
		Vector3.new(4, 2, 4),
		CONCRETE,
		Enum.Material.Concrete
	)
	for turn = 0, 3 do
		local lamp = box(
			site,
			"Floodlight",
			Vector3.zero,
			Vector3.new(4, 2.6, 0.8),
			WHITE,
			Enum.Material.Neon
		)
		lamp.CFrame = site.Frame
			* CFrame.new(x, HEIGHT, z)
			* CFrame.Angles(0, turn * math.pi / 2, 0)
			* CFrame.new(0, 0, -2.4)
			* CFrame.Angles(math.rad(-40), 0, 0)
		lamp.CanCollide = false
	end
end

local function buildGrounds(parent: Instance, random: Random)
	local site = createSite("PrisonGrounds", LEVEL)
	for _, mast in { { 2746, -3626 }, { 2858, -3484 }, { 2966, -3612 }, { 3070, -3608 } } do
		buildMast(site, mast[1], mast[2])
	end
	-- The service yard behind cell block B.
	put(site, "WaterTower", 2986, -3656, 0, 0)
	put(site, "DumpsterClosed", 2972, -3646, 0, 0)
	put(site, "DumpsterClosed", 2984, -3644, 0, 0)
	for index = 0, 2 do
		put(site, "PowerBox", 2975 + index * 8, -3570, 180, 0)
	end
	put(site, "Van", 3060, -3622, 90, 0)
	put(site, "Pallet", 3080, -3634, 0, 0)
	put(site, "CargoCrate", 3088, -3634, 0, 0)

	local function park(name: string, x: number, z: number, degrees: number)
		WorldProps.place(
			name,
			site.Frame * CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(degrees), 0),
			site.Model
		)
	end
	park("PrisonBus", 3060, -3412, 0)
	park("Van", 3134, -3384, 90)
	park("UtilityBlack", 3200, -3560, 0)
	for index = 0, 10 do
		if random:NextNumber() < 0.5 then
			local spot = CFrame.new(2751.5 + index * 11, 0.02, -3315.5)
			WorldProps.cityCar(site.Frame * spot, random, site.Model)
		end
		if random:NextNumber() < 0.4 then
			local spot = CFrame.new(2751.5 + index * 11, 0.02, -3264.5)
				* CFrame.Angles(0, math.pi, 0)
			WorldProps.cityCar(site.Frame * spot, random, site.Model)
		end
	end

	-- The forecourt's planting, signs, and lamps.
	local function plant(name: string, x: number, z: number, scale: number)
		local foot = Vector3.new(x, GROUND - 0.2, z)
		WorldPlants.plant(name, foot, scale * random:NextNumber(0.9, 1.15), random, site.Model)
	end
	for _, side in { -1, 1 } do
		for index = 0, 3 do
			local x = 2900 + side * 24
			local z = -3264 + index * 18
			WorldPlants.palm(Vector3.new(x, GROUND - 0.2, z), random, site.Model)
			plant("Hedge", 2900 + side * 20, z + 8, 0.9)
		end
		WorldArchitecture.planter(site, Vector3.new(2900 + side * 46, -0.04, -3346), 30, random)
		WorldArchitecture.planter(site, Vector3.new(2900 + side * 82, -0.04, -3346), 24, random)
		for _, z in { -3212, -3250, -3317 } do
			put(site, "StreetLight", 2900 + side * 17, z, if side > 0 then 90 else -90, 0)
		end
	end
	for _, x in { 2730, 2950, 3020 } do
		put(site, "StreetLight", x, -3308, 180, 0)
	end
	for x = 2950, 3050, 20 do
		plant("ShadeTree", x, -3322 + random:NextNumber(-4, 4), 0.85)
	end
	for x = 2670, 2730, 15 do
		plant("SmallShadeTree", x, -3346 + random:NextNumber(-4, 4), 0.9)
	end
	-- Lawns inside the wall, kept low so that the towers see over them.
	for _, tree in
		{
			{ 2668, -3410 },
			{ 2700, -3406 },
			{ 2740, -3408 },
			{ 2790, -3430 },
			{ 2850, -3432 },
			{ 2860, -3468 },
			{ 2950, -3440 },
			{ 2980, -3466 },
			{ 2950, -3470 },
			{ 2640, -3482 },
		}
	do
		plant("SmallShadeTree", tree[1], tree[2], 0.8)
	end
	for _, bench in { { 2838, -3440, 90 }, { 2838, -3460, 90 }, { 2914, -3450, -90 } } do
		put(site, "WoodBench", bench[1], bench[2], bench[3], 0)
	end
	for _, lamp in
		{
			{ 2760, -3482, 0 },
			{ 2960, -3482, 0 },
			{ 3040, -3490, 0 },
			{ 2726, -3560, 90 },
			{ 3096, -3596, 90 },
			{ 2890, -3650, 180 },
			{ 3000, -3636, 180 },
		}
	do
		put(site, "StreetLight", lamp[1], lamp[2], lamp[3], 0)
	end

	-- A monument sign greets drivers coming off the bridge.
	box(
		site,
		"MonumentSign",
		Vector3.new(2740, 3.4, -3338),
		Vector3.new(38, 8, 2.4),
		PALE,
		Enum.Material.Concrete
	)
	label(
		site,
		"PRISON ISLAND CORRECTIONS",
		Vector3.new(2740, 4.4, -3336.5),
		Vector2.new(34, 3.6),
		Vector3.zAxis
	)
	site.Model.Parent = parent
end

--[[
	The island's only landing. Visitors walk straight up to the front doors, and a
	fenced lane takes transfers around to the vehicle gate.
]]
local function buildDock(parent: Instance)
	local ground = createSite("TransferLane", LEVEL)
	pave(ground, 2916, 3098, -3234, -3218, ASPHALT, -0.03)
	pave(ground, 3082, 3098, -3275, -3234, ASPHALT, -0.03)
	WorldPort.buildFence(
		ground,
		{ Vector3.new(2918, 0, -3216), Vector3.new(3100, 0, -3216), Vector3.new(3100, 0, -3274) }
	)
	WorldPort.buildFence(
		ground,
		{ Vector3.new(2936, 0, -3236), Vector3.new(3080, 0, -3236), Vector3.new(3080, 0, -3274) }
	)
	label(
		ground,
		"Transfers Only",
		Vector3.new(2940, 7, -3236.4),
		Vector2.new(9, 2),
		-Vector3.xAxis
	)
	put(ground, "RoadBarrier", 2930, -3221, 90, 0)
	ground.Model.Parent = parent

	const TOP_Z, FOOT_Z = -3146, -3116
	local site = createSite("PrisonDock", 0)
	local function deck(x: number, z1: number, y1: number, z2: number, y2: number, width: number)
		WorldHarbor.layDeck(site, Vector3.new(x, y1, z1), Vector3.new(x, y2, z2), width)
	end
	deck(2900, -3193, LEVEL - 0.02, TOP_Z, LEVEL - 0.02, 32)
	deck(2900, TOP_Z, LEVEL - 0.02, FOOT_Z, DOCK_Y, 32)
	deck(2900, FOOT_Z, DOCK_Y, -2985, DOCK_Y, 32)
	WorldSeaside.clearSlope(Vector3.new(2900, LEVEL, TOP_Z), Vector3.new(2900, DOCK_Y, FOOT_Z), 32)
	-- A wider head, where boats are met.
	deck(2900, -3030, DOCK_Y - 0.02, -2990, DOCK_Y - 0.02, 48)
	for z = -3186, -2990, 24 do
		for _, side in { -1, 1 } do
			local width = if z > -3034 then 24.9 else 16.9
			local top = if z < TOP_Z then LEVEL + 1 else DOCK_Y + 2.6
			WorldHarbor.buildPile(site, 2900 + side * width, z, top)
		end
	end
	local rail = WorldPrisonHalls.rail
	for _, x in { 2884.4, 2915.6 } do
		rail(site, Vector3.new(x, LEVEL, -3192), Vector3.new(x, LEVEL, TOP_Z))
		rail(site, Vector3.new(x, LEVEL, TOP_Z), Vector3.new(x, DOCK_Y, FOOT_Z))
	end
	-- Out of the water, for anyone who falls in.
	WorldHarbor.layDeck(site, Vector3.new(2900, DOCK_Y, -2985), Vector3.new(2900, -5, -2968), 6)

	-- The gate and its guardhouse, halfway along the pier.
	for _, x in { 2885.5, 2900, 2914.5 } do
		box(
			site,
			"GatePost",
			Vector3.new(x, DOCK_Y + 6.5, -3100),
			Vector3.new(1.4, 13, 1.4),
			NAVY,
			Enum.Material.Metal
		)
	end
	box(
		site,
		"GateBeam",
		Vector3.new(2900, DOCK_Y + 13, -3100),
		Vector3.new(31, 3.4, 1.6),
		NAVY,
		Enum.Material.Metal
	)
	label(
		site,
		"PRISON ISLAND DOCK",
		Vector3.new(2900, DOCK_Y + 13, -3098.9),
		Vector2.new(28, 2.8),
		Vector3.zAxis
	)
	label(
		site,
		"Departures",
		Vector3.new(2900, DOCK_Y + 13, -3101.1),
		Vector2.new(20, 2.4),
		-Vector3.zAxis
	)
	put(site, "CellBars", 2888.9, -3100, 0, DOCK_Y)
	put(site, "CellBars", 2911.1, -3100, 0, DOCK_Y)
	local house = table.clone(site)
	house.Frame = CFrame.new(0, DOCK_Y, 0)
	WorldPrisonHalls.shell(house, {
		X1 = 2885,
		X2 = 2896,
		Z1 = -3086,
		Z2 = -3072,
		Height = 10,
		East = {
			Openings = { gap(-3079, 5, 8) },
		},
		South = {
			Openings = { window(2890.5, 6, 3.4, 7.6) },
		},
		North = {
			Openings = { window(2890.5, 6, 3.4, 7.6) },
		},
		West = {},
	})
	put(house, "Study_OfficeChair", 2889.5, -3079, -90)
	WorldPrisonHalls.panelLamp(house, 2890.5, -3079, 10)
	put(site, "MetalDetector", 2895.4, -3096, 0, DOCK_Y)
	for _, z in { -3060, -3040 } do
		put(site, "WoodBench", 2886, z, -90, DOCK_Y)
	end
	for _, z in { -3108, -3050, -2998 } do
		put(site, "StreetLight", 2886, z, -90, DOCK_Y)
	end
	put(site, "CargoCrate", 2912, -3068, 0, DOCK_Y)
	put(site, "CargoCrate", 2912, -3063.4, 10, DOCK_Y)
	put(site, "Cone", 2920, -3026, 0, DOCK_Y)

	WorldProps.place("PatrolBoat", CFrame.new(2864, 0, -3012), site.Model)
	WorldProps.place("PatrolBoat", CFrame.new(2868, 0, -3062), site.Model)
	local spawns = WorldHarbor.getSpawns(parent, "PRI")
	WorldHarbor.markSpawn(CFrame.new(2938, 0, -3014), "Ferry", Vector2.new(22, 70), spawns)
	WorldHarbor.markSpawn(
		CFrame.new(2900, 0, -2952) * CFrame.Angles(0, math.pi / 2, 0),
		"Medium",
		Vector2.new(13, 42),
		spawns
	)
	site.Model:SetAttribute("ReservedFor", "PrisonTransport")
	site.Model.Parent = parent
end

--[[
	Builds the prison in place of its plain blocks. The ground has to be written with
	Pads first.
]]
function Module.buildAsync(districts: Instance, landmarks: Instance)
	for _, name in LANDMARKS do
		local block = landmarks:FindFirstChild(name)
		if block then
			block:Destroy()
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = "PrisonIsland"
	folder.Parent = districts
	local random = Random.new(SEED)
	buildRoads(folder)
	buildWalks(folder)
	buildPerimeter(folder)
	buildInnerFence(folder)
	buildVehicleGate(folder)
	task.wait()
	for _, hall in WorldPrisonHalls.Halls do
		local site = hall.Build(LEVEL)
		WorldSites.finish(site, hall.Id, hall.Use, true, folder)
		task.wait()
	end
	buildRecreationYard(folder)
	buildGrounds(folder, random)
	buildDock(folder)
end

return Module

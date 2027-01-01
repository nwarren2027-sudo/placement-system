--!strict

--[[
	The places a neighborhood shares: its school, parks, corner shops, gated
	entrance, and water tower.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldPlants = require("./WorldPlants")
const WorldProps = require("./WorldProps")
const WorldRoads = require("./WorldRoads")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site

const WHITE = Color3.fromRGB(242, 240, 234)
const CREAM = Color3.fromRGB(250, 244, 228)
const BRICK = Color3.fromRGB(166, 96, 74)
const STONE = Color3.fromRGB(206, 196, 178)
const DARK_METAL = Color3.fromRGB(52, 56, 60)
const TEAL = Color3.fromRGB(34, 120, 126)
const GOLD = Color3.fromRGB(230, 176, 60)
const CORAL = Color3.fromRGB(226, 104, 84)

local box = WorldArchitecture.box
local cylinder = WorldArchitecture.cylinder
local sign = WorldArchitecture.sign

local function markFlat(part: BasePart)
	part.CanCollide = false
	part.CastShadow = false
end

-- Swings, a slide off a small tower, and a climbing frame on a soft pad.
local function buildPlayground(site: Site, center: Vector3)
	local pad = center + Vector3.yAxis * 0.1
	box(
		site,
		"PlayPad",
		pad,
		Vector3.new(46, 0.8, 28),
		Color3.fromRGB(214, 176, 122),
		Enum.Material.Sand
	)
	local tower = center + Vector3.new(-12, 0.5, 0)
	for _, x in { -3, 3 } do
		for _, z in { -3, 3 } do
			local post = tower + Vector3.new(x, 6, z)
			box(site, "TowerPost", post, Vector3.new(0.6, 12, 0.6), GOLD, Enum.Material.Metal)
		end
	end
	box(site, "TowerFloor", tower + Vector3.yAxis * 6, Vector3.new(7, 0.6, 7), TEAL)
	box(site, "TowerRoof", tower + Vector3.yAxis * 12.3, Vector3.new(8.4, 0.7, 8.4), CORAL)
	const SLIDE_LENGTH = 13.4
	local slide = box(
		site,
		"Slide",
		Vector3.zero,
		Vector3.new(SLIDE_LENGTH, 0.4, 3),
		CORAL,
		Enum.Material.Plastic
	)
	slide.CFrame = site.Frame
		* CFrame.new(tower + Vector3.new(9.4, 3.4, 0))
		* CFrame.Angles(0, 0, -math.rad(27))
	for step = 1, 6 do
		local tread = tower + Vector3.new(-3.4 - (6 - step) * 1.1, step - 0.4, 0)
		box(site, "Step", tread, Vector3.new(1.3, 0.4, 4), TEAL)
	end
	local swings = center + Vector3.new(13, 0.5, -6)
	for _, x in { -7, 7 } do
		for _, lean in { -1, 1 } do
			local leg = box(
				site,
				"SwingPost",
				Vector3.zero,
				Vector3.new(0.5, 9.6, 0.5),
				TEAL,
				Enum.Material.Metal
			)
			leg.CFrame = site.Frame
				* CFrame.new(swings + Vector3.new(x, 4.6, lean * 1.5))
				* CFrame.Angles(-lean * math.rad(18), 0, 0)
		end
	end
	box(site, "SwingBar", swings + Vector3.yAxis * 9, Vector3.new(15, 0.5, 0.5), TEAL)
	for _, x in { -3.6, 0, 3.6 } do
		box(site, "Swing", swings + Vector3.new(x, 1.8, 0), Vector3.new(2, 0.3, 1.2), DARK_METAL)
		for _, side in { -0.9, 0.9 } do
			local rope = swings + Vector3.new(x + side, 5.4, 0)
			box(site, "SwingRope", rope, Vector3.new(0.12, 7, 0.12), DARK_METAL)
		end
	end
	local frame = center + Vector3.new(13, 0.5, 7)
	for x = -6, 6, 3 do
		local rung = frame + Vector3.new(x, 7, 0)
		box(site, "ClimbingBar", rung, Vector3.new(0.4, 0.4, 5), GOLD, Enum.Material.Metal)
	end
	for _, x in { -6, 6 } do
		for _, z in { -2.5, 2.5 } do
			local post = frame + Vector3.new(x, 3.5, z)
			box(site, "ClimbingPost", post, Vector3.new(0.5, 7, 0.5), GOLD, Enum.Material.Metal)
		end
	end
end

local function buildCourt(site: Site, center: Vector3)
	local up = Vector3.yAxis
	box(
		site,
		"Court",
		center,
		Vector3.new(50, 0.8, 28),
		Color3.fromRGB(62, 108, 122),
		Enum.Material.Concrete
	)
	for _, x in { -24, 0, 24 } do
		local line = center + Vector3.new(x, 0.43, 0)
		markFlat(box(site, "CourtLine", line, Vector3.new(0.4, 0.06, 26), WHITE))
	end
	for _, side in { -1, 1 } do
		local edge = center + Vector3.new(0, 0.43, side * 13)
		markFlat(box(site, "CourtLine", edge, Vector3.new(48.4, 0.06, 0.4), WHITE))
		local pole = center + Vector3.new(side * 24.5, 6, 0)
		box(site, "HoopPole", pole, Vector3.new(0.7, 12, 0.7), DARK_METAL, Enum.Material.Metal)
		local board = center + Vector3.new(side * 23.4, 11.6, 0)
		box(site, "Backboard", board, Vector3.new(0.4, 4, 6), WHITE)
		local rim = center + up * 10.2 + Vector3.new(side * 21.8, 0, 0)
		markFlat(cylinder(site, "Rim", rim, 0.25, 2.4, CORAL, Enum.Material.Metal))
	end
end

local function buildPark(site: Site, name: string, random: Random)
	const TREES = { "ShadeTree", "SmallShadeTree", "StreetTree", "ShadeTree" }
	local width, depth = site.Width, site.Depth
	-- The park's floor is the lawn itself, so its paths sit just on it.
	const GROUND = -0.6
	local path = { Color = STONE, Material = Enum.Material.Pavement }
	WorldArchitecture.frontWalk(site, 0, 8, path)
	box(
		site,
		"ParkPath",
		Vector3.new(0, GROUND + 0.1, -depth / 2 + 6),
		Vector3.new(width - 8, 0.9, 6),
		STONE,
		Enum.Material.Pavement
	)
	buildPlayground(site, Vector3.new(-width / 2 + 30, GROUND, 8))
	if width > 125 then
		buildCourt(site, Vector3.new(width / 2 - 31, GROUND, 10))
	else
		WorldArchitecture.patioTable(site, Vector3.new(26, GROUND, 6), TEAL)
		WorldArchitecture.patioTable(site, Vector3.new(42, GROUND, 14), CORAL)
	end
	for index = -2, 2 do
		local x = index * width / 5
		if index ~= 0 then
			WorldArchitecture.bench(site, Vector3.new(x, GROUND + 0.4, -depth / 2 + 11))
		end
		local tree = TREES[index % #TREES + 1]
		local foot = site.Frame * Vector3.new(x + 6, GROUND, depth / 2 - 5)
		WorldPlants.plant(tree, foot, random:NextNumber(0.85, 1.1), random, site.Model)
	end
	local board = Vector3.new(10, 3.4, -depth / 2 + 1)
	box(site, "SignBase", board - Vector3.yAxis * 3, Vector3.new(14, 2, 1.6), STONE)
	sign(site, `{name} Park`, board, Vector2.new(13, 4), TEAL, CREAM)
end

local function buildSchool(site: Site, yard: number, random: Random)
	const HALL, FLOOR = 50, WorldArchitecture.FloorHeight
	const WALL_TOP = FLOOR * 2
	local width, depth = site.Width, site.Depth
	WorldArchitecture.grounds(site, random)
	WorldArchitecture.driveway(site, -width / 2 + 14, 18)

	-- The entrance hall, with a two-story classroom wing on each side.
	local hall = table.clone(site)
	hall.Width = HALL
	WorldArchitecture.groundFloor(hall, {
		Width = HALL,
		Depth = depth,
		Height = 18,
		Trim = CREAM,
		TrimMaterial = Enum.Material.Limestone,
		IsHollow = true,
	})
	box(
		site,
		"HallTop",
		Vector3.new(0, (18 + WALL_TOP + 6) / 2, 0),
		Vector3.new(HALL - 1, WALL_TOP + 6 - 18, depth - 1),
		CREAM,
		Enum.Material.Limestone
	)
	WorldArchitecture.roof(site, Vector3.yAxis * (WALL_TOP + 6), HALL, depth, TEAL)
	local title = Vector3.new(0, WALL_TOP - 1, -depth / 2 - 0.2)
	sign(site, "Solmare Elementary", title, Vector2.new(HALL - 6, 7), TEAL, CREAM)
	local wing = (width - HALL) / 2
	local wingDepth = depth - 14
	for _, side in { -1, 1 } do
		local x = side * (HALL + wing) / 2
		box(
			site,
			"Wing",
			Vector3.new(x, WALL_TOP / 2, 2),
			Vector3.new(wing, WALL_TOP, wingDepth),
			BRICK,
			Enum.Material.Brick
		)
		local capSize = Vector3.new(wing + 1, 2, wingDepth + 1.4)
		box(site, "WingCap", Vector3.new(x, WALL_TOP + 1, 2), capSize, CREAM)
		for floor = 0, 1 do
			for index = -1, 1 do
				for _, face in { -1, 1 } do
					local at = Vector3.new(
						x + index * wing / 3.2,
						6.5 + floor * FLOOR,
						2 + face * wingDepth / 2
					)
					box(site, "WindowFrame", at, Vector3.new(13, 7, 0.5), WHITE)
					local pane = box(
						site,
						"Window",
						at,
						Vector3.new(12, 6, 0.8),
						Color3.fromRGB(96, 132, 150),
						Enum.Material.Glass
					)
					pane.Reflectance = 0.12
				end
			end
		end
	end

	local pole = Vector3.new(HALL / 2 + 8, 16, -depth / 2 - 14)
	cylinder(site, "FlagPole", pole, 32, 0.6, WHITE, Enum.Material.Metal)
	local flag = pole + Vector3.new(3.6, 12, 0)
	markFlat(box(site, "Flag", flag, Vector3.new(7, 4.4, 0.2), GOLD, Enum.Material.Fabric))
	local back = Vector3.new(0, -0.5, depth / 2 + yard / 2)
	buildPlayground(site, back + Vector3.new(-44, 0, 0))
	buildCourt(site, back + Vector3.new(38, 0, 0))
end

local function buildShops(site: Site, name: string, random: Random)
	const HEIGHT = 18
	const SHOPS = { "Bakery", "Barber", "Laundry", "Books" }
	local width, depth = site.Width, site.Depth
	WorldArchitecture.grounds(site, random)
	WorldArchitecture.driveway(site, width / 2 - 8, 12)
	WorldArchitecture.groundFloor(site, {
		Width = width,
		Depth = depth,
		Height = HEIGHT,
		Trim = CREAM,
		TrimMaterial = Enum.Material.WoodPlanks,
		Shops = SHOPS,
		Awning = if name:find("Beach") then CORAL else TEAL,
		IsHollow = true,
	})
	WorldArchitecture.roof(site, Vector3.yAxis * HEIGHT, width, depth, WHITE)
	local board = Vector2.new(math.min(width * 0.6, 40), 5)
	sign(site, name, Vector3.new(0, HEIGHT + 5.5, -depth / 2 - 0.3), board, TEAL, CREAM)
	for _, side in { -1, 1 } do
		local post = Vector3.new(side * board.X * 0.35, HEIGHT + 2.5, -depth / 2 + 0.4)
		box(site, "SignPost", post, Vector3.new(0.7, 6, 0.7), DARK_METAL)
		local shelf = CFrame.new(side * width * 0.3, 0, depth / 2 - 8)
		WorldProps.place("Metal Shelf", site.Frame * shelf, site.Model)
	end
	WorldProps.place("PastryCase", site.Frame * CFrame.new(-9, 0, 6), site.Model)
	WorldArchitecture.patioTable(site, Vector3.new(-width * 0.28, 0, -depth / 2 - 9), CORAL)
end

local Module = {}

--[[
	Builds a shared place on its site. yard is how far its grounds run behind it.
]]
function Module.buildShared(site: Site, use: string, name: string, yard: number, random: Random)
	if use == "School" then
		buildSchool(site, yard, random)
	elseif use == "Park" then
		buildPark(site, name, random)
	elseif use == "Shops" then
		buildShops(site, name, random)
	else
		error(`There is no shared place called {use}`)
	end
end

--[[
	A gated entrance across a street: stone walls, a guard booth, and barrier arms
	that stand open.
]]
function Module.buildGate(
	field: WorldTerrain.Field,
	road: WorldRoads.Road,
	index: number,
	name: string,
	parent: Instance
)
	const WALL = 30
	local point = road.Points[index]
	-- The front faces traffic coming in, which follows the road's points.
	local ahead = (road.Points[index + 1] - road.Points[index - 1]) * Vector3.new(1, 0, 1)
	local model = Instance.new("Model")
	model.Name = `{name} Gate`
	local site: Site = {
		Frame = CFrame.lookAlong(point + Vector3.yAxis * 0.6, -ahead),
		Width = 0,
		Depth = 0,
		Base = 0,
		Gap = 0,
		Walk = 0,
		WalkDrop = 0,
		Model = model,
	}
	local edge = road.Half + road.Walk
	for _, side in { -1, 1 } do
		local pillar = Vector3.new(side * (edge + 1.5), 5, 0)
		box(site, "GatePillar", pillar, Vector3.new(4, 14, 4), STONE, Enum.Material.Limestone)
		box(site, "PillarCap", pillar + Vector3.yAxis * 7.4, Vector3.new(5, 0.8, 5), WHITE)
		local lamp = box(
			site,
			"PillarLamp",
			pillar + Vector3.yAxis * 8.8,
			Vector3.new(1.6, 2, 1.6),
			Color3.fromRGB(255, 232, 186),
			Enum.Material.Neon
		)
		lamp.CastShadow = false
		-- The wall steps with the ground on each side, and stops short where a
		-- hillside is too steep for it.
		const MAX_STEP = 3
		const PIECES = 3
		for piece = 1, PIECES do
			local x = side * (edge + 3.5 + (piece - 0.5) * WALL / PIECES)
			local world = site.Frame * Vector3.new(x, 0, 0)
			local ground = field.GetHeight(world.X, world.Z) - site.Frame.Y
			if piece == PIECES and math.abs(ground) > MAX_STEP then
				break
			end
			local size = Vector3.new(WALL / PIECES, 17, 2)
			local step = math.clamp(ground, -MAX_STEP, MAX_STEP)
			local center = Vector3.new(x, step - 0.5, 0)
			box(site, "GateWall", center, size, STONE, Enum.Material.Limestone)
		end
		-- One arm for each direction, raised out of the way.
		local hinge = Vector3.new(side * (road.Half + 0.8), 1.8, 3)
		box(site, "ArmPost", hinge, Vector3.new(1.4, 4, 1.4), DARK_METAL, Enum.Material.Metal)
		local arm = box(site, "GateArm", Vector3.zero, Vector3.new(0.5, 15, 0.5), WHITE)
		arm.CFrame = site.Frame
			* CFrame.new(hinge + Vector3.yAxis * 1.4)
			* CFrame.Angles(0, 0, side * math.rad(12))
			* CFrame.new(0, 7.5, 0)
		local board = Vector3.new(side * (edge + 8.6), 5.2, -1.3)
		sign(site, name, board, Vector2.new(9.6, 2.8), TEAL, CREAM)
		local bed = site.Frame * Vector3.new(side * (edge + 1.5), 0, -5)
		local ground = Vector3.new(bed.X, field.GetHeight(bed.X, bed.Z) - 0.2, bed.Z)
		local random = Random.new(index + side)
		WorldPlants.plant("RoyalPalm", ground, 1.1, random, model)
	end
	-- The booth stands outside the sidewalk, on the side for arriving cars.
	local boothX = -(edge + 9)
	local world = site.Frame * Vector3.new(boothX, 0, 9)
	local ground = field.GetHeight(world.X, world.Z) - site.Frame.Y
	local booth = Vector3.new(boothX, math.max(ground, 0) + 0.4, 9)
	box(site, "BoothBase", booth - Vector3.yAxis * 3, Vector3.new(11, 7, 11), STONE)
	box(site, "BoothWall", booth + Vector3.yAxis * 2.5, Vector3.new(9, 4, 9), WHITE)
	box(
		site,
		"BoothGlass",
		booth + Vector3.yAxis * 6.5,
		Vector3.new(8.6, 4, 8.6),
		Color3.fromRGB(110, 146, 160),
		Enum.Material.Glass
	)
	box(
		site,
		"BoothRoof",
		booth + Vector3.yAxis * 9,
		Vector3.new(12, 1, 12),
		Color3.fromRGB(166, 84, 60),
		Enum.Material.ClayRoofTiles
	)
	model.Parent = parent
end

--[[
	Swaps the water tower's plain block for a tank on legs, at the same height.
]]
function Module.buildWaterTower(landmarks: Instance)
	const LEGS = 6
	local block = landmarks:FindFirstChild("SuburbWaterTower")
	if not block or not block:IsA("BasePart") then
		error("Landmarks has no block named SuburbWaterTower")
	end
	local size, height = block.Size, block.Size.Y
	local model = Instance.new("Model")
	model.Name = block.Name
	local site: Site = {
		Frame = CFrame.new(block.Position - Vector3.yAxis * height / 2),
		Width = size.X,
		Depth = size.Z,
		Base = 0,
		Gap = 0,
		Walk = 0,
		WalkDrop = 0,
		Model = model,
	}
	local place = block:GetAttribute("Place")
	block:Destroy()

	local tankY = height - 34
	local up = Vector3.yAxis
	cylinder(site, "Riser", up * tankY / 2, tankY, 9, WHITE, Enum.Material.Metal)
	for index = 1, LEGS do
		local turn = CFrame.Angles(0, index / LEGS * 2 * math.pi, 0)
		local foot, head = turn * Vector3.new(0, 0, 32), turn * Vector3.new(0, tankY, 22)
		local leg = box(
			site,
			"Leg",
			Vector3.zero,
			Vector3.new(3, 3, (head - foot).Magnitude),
			WHITE,
			Enum.Material.Metal
		)
		leg.CFrame = site.Frame * CFrame.lookAt(foot:Lerp(head, 0.5), head)
		for _, share in { 0.35, 0.68 } do
			local nextTurn = CFrame.Angles(0, (index + 1) / LEGS * 2 * math.pi, 0)
			local from = foot:Lerp(head, share)
			local to = (nextTurn * Vector3.new(0, 0, 32)):Lerp(
				nextTurn * Vector3.new(0, tankY, 22),
				share
			)
			local brace = box(
				site,
				"Brace",
				Vector3.zero,
				Vector3.new(1.2, 1.2, (to - from).Magnitude),
				WHITE,
				Enum.Material.Metal
			)
			brace.CFrame = site.Frame * CFrame.lookAt(from:Lerp(to, 0.5), to)
		end
	end
	cylinder(site, "Walkway", up * tankY, 1.2, 62, DARK_METAL, Enum.Material.DiamondPlate)
	cylinder(site, "Tank", up * (tankY + 13), 26, 54, WHITE, Enum.Material.Metal)
	cylinder(site, "TankBand", up * (tankY + 13), 9, 54.6, TEAL, Enum.Material.Metal)
	for step = 1, 3 do
		local diameter = 54 - step * 13
		local y = tankY + 26 + (step - 0.5) * 3
		cylinder(site, "TankTop", up * y, 3, diameter, WHITE, Enum.Material.Metal)
	end
	for turn = 0, 3 do
		local face = table.clone(site)
		face.Frame *= CFrame.Angles(0, turn * math.pi / 2, 0)
		local at = Vector3.new(0, tankY + 13, -27.6)
		sign(face, "SOLMARE", at, Vector2.new(26, 7), TEAL, CREAM)
	end
	model:SetAttribute("Place", place)
	model.Parent = landmarks
end

return Module

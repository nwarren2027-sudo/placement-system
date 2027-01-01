--!strict

const WorldBeach = require("./WorldBeach")
const WorldBridges = require("./WorldBridges")
const WorldCommercial = require("./WorldCommercial")
const WorldDowntown = require("./WorldDowntown")
const WorldIndustrial = require("./WorldIndustrial")
const WorldInteriors = require("./WorldInteriors")
const WorldIslands = require("./WorldIslands")
const WorldLayout = require("./WorldLayout")
const WorldMarina = require("./WorldMarina")
const WorldPlants = require("./WorldPlants")
const WorldPrison = require("./WorldPrison")
const WorldRoads = require("./WorldRoads")
const WorldSouthside = require("./WorldSouthside")
const WorldStreetscape = require("./WorldStreetscape")
const WorldSuburbs = require("./WorldSuburbs")
const WorldTerrain = require("./WorldTerrain")

const ROOT_NAME = "SolmareBay"
const MAX_PART_SIZE = 2048
const SPAWN_CLEARANCE = 60
const LAYOUT_SEED = 2026
const BUILDING_SPACING = 24
const BUILDING_COAST_GAP = 95
const BUILDING_MAX_SLOPE = 16
const STYLE_MIXING = 110
-- Sites now under water that still use up their random draws. Without them every
-- later building in the city would change.
const SPENT_SITES = {
	10539,
	11534,
	12957,
	21268,
	22750,
	25167,
	38890,
	54128,
	56938,
	60527,
	65907,
	80533,
}
const MANGROVE_COUNT = 260

const PARKING_LOT_SIZE = Vector2.new(84, 120)
const PARKING_LOTS = {
	FinancialDistrict = 1,
	CommercialDistrict = 4,
	Southside = 2,
	IndustrialDistrict = 2,
	MarinaDistrict = 2,
} :: { [string]: number? }

const BOAT_ROUTE_Y = 2.6

type Circle = { Center: Vector2, Radius: number }

local function createFolder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function createPart(name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function createLabel(text: string, position: Vector3, parent: Instance)
	local anchor = createPart(text, Vector3.one, CFrame.new(position), Color3.new(1, 1, 1))
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(#text * 7 + 10, 17)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(20, 25, 35)
	label.BackgroundTransparency = 0.25
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextSize = 11
	label.Parent = billboard

	billboard.Parent = anchor
	anchor.Parent = parent
end

local function buildOceanBoundary(parent: Instance)
	local extent = WorldLayout.OceanHalfExtent
	local segments = math.ceil(extent * 2 / MAX_PART_SIZE)
	local length = extent * 2 / segments
	for index = 1, segments do
		local offset = -extent + (index - 0.5) * length
		for _, side in { -1, 1 } do
			local walls = {
				createPart(
					"BoundaryX",
					Vector3.new(8, 1000, length),
					CFrame.new(side * extent, 400, offset),
					Color3.new(1, 1, 1)
				),
				createPart(
					"BoundaryZ",
					Vector3.new(length, 1000, 8),
					CFrame.new(offset, 400, side * extent),
					Color3.new(1, 1, 1)
				),
			}
			for _, wall in walls do
				wall.Transparency = 1
				wall.CanQuery = false
				wall.Parent = parent
			end
		end
	end
end

local function getKeepOutCircles(network: WorldRoads.Network): { Circle }
	local circles = { { Center = WorldLayout.SpawnPosition, Radius = SPAWN_CLEARANCE } }
	for _, landmark in WorldLayout.Landmarks do
		local size = landmark.Size
		table.insert(circles, {
			Center = landmark.Position,
			Radius = Vector2.new(size.X, size.Z).Magnitude / 2 + 14,
		})
	end
	for _, road in network.Roads do
		local turnaround = road.CulDeSac
		if turnaround then
			table.insert(circles, {
				Center = Vector2.new(turnaround.X, turnaround.Z),
				Radius = WorldRoads.CulDeSacRadius + 6,
			})
		end
	end
	return circles
end

local function isClear(circles: { Circle }, center: Vector2, radius: number): boolean
	for _, circle in circles do
		if (circle.Center - center).Magnitude < circle.Radius + radius then
			return false
		end
	end
	return true
end

local function getCornerHeights(
	field: WorldTerrain.Field,
	center: Vector2,
	footprint: Vector2,
	forward: Vector2
): (number, number)
	local lowest, highest = math.huge, -math.huge
	local right = Vector2.new(-forward.Y, forward.X)
	for _, x in { -0.5, 0.5 } do
		for _, z in { -0.5, 0.5 } do
			local corner = center + right * x * footprint.X + forward * z * footprint.Y
			local height = field.GetHeight(corner.X, corner.Y)
			lowest = math.min(lowest, height)
			highest = math.max(highest, height)
		end
	end
	return lowest, highest
end

local function isOffRoads(
	network: WorldRoads.Network,
	center: Vector2,
	footprint: Vector2,
	forward: Vector2
): boolean
	local right = Vector2.new(-forward.Y, forward.X)
	for x = -0.5, 0.5, 0.25 do
		for z = -0.5, 0.5, 0.25 do
			local point = center + right * x * footprint.X + forward * z * footprint.Y
			if WorldRoads.getRoad(network, point) < 3 then
				return false
			end
		end
	end
	return true
end

local function getBuildingSites(random: Random): { Vector2 }
	local sites = {}
	for x = -4000, 2600, BUILDING_SPACING do
		for z = -3500, 3500, BUILDING_SPACING do
			local jitter = Vector2.new(random:NextNumber(), random:NextNumber()) * BUILDING_SPACING
			table.insert(sites, Vector2.new(x, z) + jitter)
		end
	end
	random:Shuffle(sites)
	return sites
end

local function buildParkingLots(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	sites: { Vector2 },
	taken: { Circle },
	parent: Instance
)
	local remaining = table.clone(PARKING_LOTS)
	local radius = PARKING_LOT_SIZE.Magnitude / 2
	for _, site in sites do
		local district = if site.X < 0 then WorldLayout.getDistrictAt(site) else nil
		local wanted = if district then remaining[district.Name] or 0 else 0
		if not district or wanted == 0 then
			continue
		end
		local roadDistance, forward, roadPoint, road = WorldRoads.getRoad(network, site)
		if not roadPoint or not road or roadDistance < radius or roadDistance > radius + 14 then
			continue
		end
		-- Lots stay off the expressway, which has no driveways.
		if roadPoint.Y > WorldLayout.LandY + 4 or not isClear(taken, site, radius) then
			continue
		end
		local lowest, highest = getCornerHeights(field, site, PARKING_LOT_SIZE, forward)
		if highest - lowest > 0.6 or field.GetCoast(site.X, site.Y) < 140 then
			continue
		end
		local toLot = (Vector3.new(site.X, roadPoint.Y, site.Y) - roadPoint).Unit
		local curb = roadPoint + toLot * road.Half
		WorldRoads.buildParkingLot(field, site, PARKING_LOT_SIZE, forward, curb, parent)
		remaining[district.Name] = wanted - 1
		table.insert(taken, { Center = site, Radius = radius })
	end
end

local function buildCity(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	parent: Instance,
	parkingParent: Instance
)
	local random = Random.new(LAYOUT_SEED)
	local folders = {}
	for _, district in WorldLayout.Districts do
		folders[district.Name] = createFolder(district.Name, parent)
	end
	local beach = WorldLayout.BeachDistrict
	folders[beach.Name] = createFolder(beach.Name, parent)

	local taken = getKeepOutCircles(network)
	local sites = getBuildingSites(random)
	buildParkingLots(field, network, sites, taken, parkingParent)
	for index, site in sites do
		if table.find(SPENT_SITES, index) then
			random:NextNumber()
			random:NextNumber()
		end
		-- Stops short of Prison Island, which lies to the north.
		local isBeach = site.X > 1400 and site.Y > -2550
		local coast = field.GetCoast(site.X, site.Y)
		local coastGap = math.max(BUILDING_COAST_GAP, field.GetSandWidth(site.X, site.Y) + 25)
		if coast < coastGap then
			continue
		end

		local district: WorldLayout.District?, closeness = nil, 0
		if isBeach then
			district = beach
			closeness = math.clamp(1 - math.abs(site.Y) / 2200, 0, 1)
		elseif site.X < 0 then
			-- Reading the district a little way off mixes styles near borders.
			local drift = Vector2.new(random:NextNumber(-1, 1), random:NextNumber(-1, 1))
			district, closeness = WorldLayout.getDistrictAt(site + drift * STYLE_MIXING)
		end
		if not district then
			continue
		end

		local buildings = district.Buildings
		local footprint = buildings.Footprint * random:NextNumber(0.75, 1.15)
		local radius = footprint.Magnitude * 0.46 + buildings.Gap / 2
		local roadDistance, forward = WorldRoads.getRoad(network, site)
		if roadDistance < footprint.X / 2 + 4 or not isClear(taken, site, radius) then
			continue
		end
		if not isOffRoads(network, site, footprint, forward) then
			continue
		end
		local lowest, highest = getCornerHeights(field, site, footprint, forward)
		if lowest < 6 or highest - lowest > BUILDING_MAX_SLOPE then
			continue
		end

		-- Heights rise toward the core, so skylines step down into neighbors.
		local scale = random:NextNumber(0.35, 1) * (0.3 + 0.7 * math.min(closeness * 1.6, 1))
		local height = buildings.MinHeight + (buildings.MaxHeight - buildings.MinHeight) * scale
		local bottom = lowest - 2
		local top = highest + height
		local position = Vector3.new(site.X, (bottom + top) / 2, site.Y)
		local block = createPart(
			"BuildingMass",
			Vector3.new(footprint.X, top - bottom, footprint.Y),
			CFrame.lookAlong(position, Vector3.new(forward.X, 0, forward.Y)),
			district.Color:Lerp(Color3.new(1, 1, 1), random:NextNumber(0.1, 0.55))
		)
		block.Parent = folders[district.Name]
		table.insert(taken, { Center = site, Radius = radius })
	end
end

local function buildDistrictLabels(labels: Instance)
	for _, district in WorldLayout.Districts do
		local center = district.Zones[1].Center
		local position = Vector3.new(center.X, district.Buildings.MaxHeight + 300, center.Y)
		createLabel(district.Label, position, labels)
	end
	for _, territory in WorldSouthside.Territories do
		local center = territory.Center
		createLabel(territory.Label, Vector3.new(center.X, 200, center.Y), labels)
	end
	local beach = WorldLayout.BeachDistrict
	local center = beach.Zones[1].Center
	createLabel(beach.Label, Vector3.new(center.X, 450, center.Y), labels)
end

local function createDeck(name: string, from: Vector3, to: Vector3, width: number, color: Color3)
	local thickness = 2
	local length = (to - from).Magnitude
	local cframe = CFrame.lookAt(from:Lerp(to, 0.5), to) * CFrame.new(0, -thickness / 2, 0)
	return createPart(name, Vector3.new(width, thickness, length), cframe, color)
end

local function buildBoatRoute(route: WorldLayout.Route, parent: Instance)
	for index = 1, #route.Points - 1 do
		local from, to = route.Points[index], route.Points[index + 1]
		local line = createDeck(
			"Segment",
			Vector3.new(from.X, BOAT_ROUTE_Y, from.Y),
			Vector3.new(to.X, BOAT_ROUTE_Y, to.Y),
			WorldLayout.RouteWidths[route.Class],
			Color3.new(1, 1, 1)
		)
		line.CanCollide = false
		line.Material = Enum.Material.Neon
		line.Transparency = 0.4
		line.Parent = parent
	end
end

local function buildRoutesAsync(
	field: WorldTerrain.Field,
	network: WorldRoads.Network,
	parent: Instance
)
	WorldRoads.buildAsync(network, parent)
	WorldBridges.build(network, field, createFolder("Bridges", parent))
	local boatRoutes = createFolder("BoatRoutes", parent)
	for _, route in WorldLayout.Routes do
		if route.Class == "BoatRoute" then
			buildBoatRoute(route, createFolder(route.Name, boatRoutes))
		end
	end
end

local function buildLandmarks(field: WorldTerrain.Field, parent: Instance)
	for _, landmark in WorldLayout.Landmarks do
		local position = landmark.Position
		local size = landmark.Size
		local footprint = Vector2.new(size.X, size.Z)
		local lowest, highest = getCornerHeights(field, position, footprint, Vector2.yAxis)
		local bottom = lowest - 2
		local top = highest + size.Y
		local part = createPart(
			landmark.Name,
			Vector3.new(size.X, top - bottom, size.Z),
			CFrame.new(position.X, (bottom + top) / 2, position.Y),
			landmark.Color
		)
		part:SetAttribute("Place", landmark.Place)
		part.Parent = parent
	end
end

local function buildOverviewMarkers(parent: Instance)
	for _, label in WorldLayout.IslandLabels do
		local position = Vector3.new(label.Position.X, label.Height, label.Position.Y)
		createLabel(label.Text, position, parent)
	end

	local scaleBar = createPart(
		"ScaleBar1000Studs",
		Vector3.new(1000, 4, 40),
		CFrame.new(-3400, 4, 3700),
		Color3.fromRGB(255, 220, 60)
	)
	scaleBar.Parent = parent
	createLabel("Scale: 1000 studs", Vector3.new(-3400, 40, 3700), parent)

	local northArrow = createPart(
		"NorthArrow",
		Vector3.new(40, 4, 500),
		CFrame.new(-4250, 4, -3600),
		Color3.fromRGB(255, 80, 60)
	)
	northArrow.Parent = parent
	createLabel("North", Vector3.new(-4250, 40, -3950), parent)
end

local function buildMangroves(field: WorldTerrain.Field, parent: Instance)
	local random = Random.new(LAYOUT_SEED)
	for _, marsh in WorldLayout.Marshes do
		local planted = 0
		for _ = 1, MANGROVE_COUNT * 12 do
			if planted >= MANGROVE_COUNT / #WorldLayout.Marshes then
				break
			end
			local angle = random:NextNumber(0, 2 * math.pi)
			local reach = marsh.Radius * 0.85 * math.sqrt(random:NextNumber())
			local x = marsh.Center.X + math.cos(angle) * reach
			local z = marsh.Center.Y + math.sin(angle) * reach
			local ground = field.GetHeight(x, z)
			if ground < -2 or ground > 7 or field.GetRoad(Vector2.new(x, z)) < 30 then
				continue
			end
			planted += 1
			local foot = Vector3.new(x, ground - 0.3, z)
			if WorldStreetscape.isEmpty(foot + Vector3.yAxis * 8, Vector3.new(8, 12, 8)) then
				local name = if random:NextNumber() < 0.7 then "Mangrove" else "SmallMangrove"
				WorldPlants.plant(name, foot, random:NextNumber(1.3, 2.3), random, parent)
			end
		end
	end
end

local function addShoreRocks(field: WorldTerrain.Field)
	local random = Random.new(LAYOUT_SEED)
	for _, landmass in WorldLayout.Landmasses do
		if landmass.Name ~= "PrisonIsland" then
			continue
		end
		for _, point in WorldLayout.smoothPoints(landmass.Outline, true) do
			local isNearDock = false
			for _, dock in WorldLayout.Docks do
				isNearDock = isNearDock or (dock.Position - point).Magnitude < 150
			end
			if isNearDock or field.GetRoad(point) < 60 then
				continue
			end
			local x = point.X + random:NextNumber(-12, 12)
			local z = point.Y + random:NextNumber(-12, 12)
			local radius = random:NextNumber(7, 15)
			workspace.Terrain:FillBall(
				Vector3.new(x, field.GetHeight(x, z), z),
				radius,
				Enum.Material.Rock
			)
		end
	end
end

local function styleTerrain()
	local terrain = workspace.Terrain
	terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(104, 146, 66))
	terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(74, 118, 56))
	terrain:SetMaterialColor(Enum.Material.Sand, Color3.fromRGB(232, 214, 172))
	terrain:SetMaterialColor(Enum.Material.Pavement, Color3.fromRGB(168, 163, 154))
	terrain.WaterColor = Color3.fromRGB(22, 128, 150)
	terrain.WaterTransparency = 0.45
	terrain.WaterReflectance = 0.6
end

local Module = {}

--[[
	Rebuilds the terrain and blockout from WorldLayout. Run it only in edit mode:
	it clears all terrain and replaces Workspace.SolmareBay, so later hand-made
	terrain or anything placed in that folder is lost.
]]
function Module.buildAsync(): Folder
	local field = WorldTerrain.createFieldAsync()
	local network = WorldRoads.createNetworkAsync(field)
	field.SetGradedLines(WorldRoads.getGradedLines(network, field))

	local existing = workspace:FindFirstChild(ROOT_NAME)
	if existing then
		existing:Destroy()
	end
	local root = createFolder(ROOT_NAME, workspace)
	local labels = createFolder("OverviewLabels", root)
	buildOceanBoundary(createFolder("OceanBoundary", root))
	local transport = createFolder("Transport", root)
	local parking = createFolder("Parking", transport)
	local districts = createFolder("Districts", root)
	buildCity(field, network, districts, parking)
	-- The planned streets come second, so that they leave every other district's
	-- blocks where they were.
	WorldRoads.addPlannedStreets(network, field, WorldLayout.NeighborhoodStreets)
	WorldRoads.addPlannedStreets(network, field, WorldLayout.BeachStreets)
	local lines = WorldRoads.getGradedLines(network, field)
	field.SetGradedLines(lines)
	local suburbs = WorldSuburbs.plan(field, network, districts, parking)
	local pads = table.clone(suburbs.Pads)
	table.move(WorldPrison.Pads, 1, #WorldPrison.Pads, #pads + 1, pads)
	table.move(WorldIslands.Pads, 1, #WorldIslands.Pads, #pads + 1, pads)
	field.SetPads(pads)
	local islands = WorldIslands.plan(field)
	table.move(islands.Lines, 1, #islands.Lines, #lines + 1, lines)
	field.SetGradedLines(lines)
	WorldTerrain.writeAsync(field)
	addShoreRocks(field)
	styleTerrain()

	buildDistrictLabels(labels)
	buildRoutesAsync(field, network, transport)
	local landmarks = createFolder("Landmarks", root)
	buildLandmarks(field, landmarks)
	WorldDowntown.buildAsync(field, network, districts, landmarks)
	WorldCommercial.buildAsync(field, network, districts, landmarks, parking)
	WorldSuburbs.buildAsync(field, network, districts, landmarks, suburbs)
	WorldSouthside.buildAsync(field, network, districts, landmarks, parking)
	WorldIndustrial.buildAsync(field, network, districts, landmarks, parking)
	WorldMarina.buildAsync(field, network, districts, landmarks, parking)
	WorldBeach.buildAsync(field, network, districts, landmarks, parking)
	WorldPrison.buildAsync(districts, landmarks)
	WorldIslands.buildAsync(field, islands, districts, landmarks)
	buildMangroves(field, createFolder("Vegetation", root))
	buildOverviewMarkers(labels)
	WorldInteriors.buildAsync(root)
	return root
end

return Module

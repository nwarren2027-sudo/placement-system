--!strict

--[[
	Pieces shared by the five smaller islands: paths that follow the land, docks,
	rocky shores, and planting. Everything is placed in world X and Z.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldHarbor = require("./WorldHarbor")
const WorldHouses = require("./WorldHouses")
const WorldLayout = require("./WorldLayout")
const WorldPlants = require("./WorldPlants")
const WorldRoads = require("./WorldRoads")
const WorldSeaside = require("./WorldSeaside")
const WorldSites = require("./WorldSites")
const WorldStreetscape = require("./WorldStreetscape")
const WorldTerrain = require("./WorldTerrain")

type Site = WorldArchitecture.Site
type Field = WorldTerrain.Field
export type PathSpec = {
	Name: string,
	Points: { Vector2 },
	Width: number,
	Surface: WorldArchitecture.Surface,
	IsClosed: boolean?,
	-- The heights of its ends, where the ground alone wouldn't give them.
	StartY: number?,
	EndY: number?,
	-- Climbs at one steady slope between its ends, whatever the ground does.
	IsEven: boolean?,
	-- Laid as stairs. Needs IsEven.
	IsSteps: boolean?,
}
export type Path = { Spec: PathSpec, Road: WorldRoads.Road }
export type Boat = {
	-- From the shore end of the dock to the boat's middle.
	At: number,
	-- 1 for the right when looking out to sea, -1 for the left.
	Side: number,
	-- Left out for a berth kept open for a player's boat.
	Prop: string?,
	Beam: number,
	Length: number,
	Class: ("Small" | "Medium" | "Large" | "Ferry")?,
}
export type Landing = {
	Name: string,
	Foot: Vector3,
	Out: Vector3,
	Ramp: number,
	Length: number,
	Width: number,
	DeckY: number?,
	-- Width of the crosspiece at the far end.
	Head: number?,
	-- The gate's two boards, for people leaving and arriving.
	Front: string?,
	Back: string?,
	Boats: { Boat },
}

const NAVY = Color3.fromRGB(26, 54, 88)
const CREAM = Color3.fromRGB(246, 238, 220)
const POST = Color3.fromRGB(104, 82, 64)
const SEABED_ROCK = -4

local box = WorldArchitecture.box

local Module = {}

Module.put = WorldHarbor.put

--[[
	A level yard for the terrain writer. size is its width and depth, and degrees
	turns it the way a building's front turns: 0 faces north and 180 south.
]]
function Module.createPad(
	x: number,
	z: number,
	size: Vector2,
	level: number,
	degrees: number?
): WorldTerrain.Pad
	local half = size.Y / 2
	return {
		Frame = CFrame.new(x, level, z) * CFrame.Angles(0, math.rad(degrees or 0), 0),
		HalfWidth = size.X / 2,
		Back = half,
		Front = half,
		Curb = half + 1,
		CurbLevel = level,
		CurbSlope = 0,
	}
end

local function createSides(points: { Vector3 }): { Vector3 }
	local sides = {}
	for index = 1, #points do
		local along = points[math.min(index + 1, #points)] - points[math.max(index - 1, 1)]
		table.insert(sides, along:Cross(Vector3.yAxis).Unit)
	end
	return sides
end

local function findHeight(paths: { Path }, spot: Vector2): number?
	const JOIN = 8
	for _, path in paths do
		for _, point in path.Road.Points do
			if (Vector2.new(point.X, point.Z) - spot).Magnitude < path.Spec.Width / 2 + JOIN then
				return point.Y
			end
		end
	end
	return nil
end

--[[
	Finds the height of every path from the natural ground, evened out so that slopes
	are easy to walk. A path that starts or ends at an earlier one joins it level.
]]
function Module.planPaths(field: Field, specs: { PathSpec }): { Path }
	const STEP, LOWEST, PASSES = 6, 5, 24
	local paths: { Path } = {}
	for _, spec in specs do
		local corners = WorldLayout.smoothPoints(spec.Points, spec.IsClosed == true)
		if spec.IsClosed then
			table.insert(corners, corners[1])
		end
		local spots = {}
		for index = 1, #corners - 1 do
			local from, to = corners[index], corners[index + 1]
			local steps = math.max(math.ceil((to - from).Magnitude / STEP), 1)
			for step = 0, steps - 1 do
				table.insert(spots, from:Lerp(to, step / steps))
			end
		end
		table.insert(spots, corners[#corners])

		local heights = {}
		for index, spot in spots do
			heights[index] = math.max(field.GetHeight(spot.X, spot.Y) + 0.7, LOWEST)
		end
		local last = #spots
		if not spec.IsClosed then
			heights[1] = spec.StartY or findHeight(paths, spots[1]) or heights[1]
			heights[last] = spec.EndY or findHeight(paths, spots[last]) or heights[last]
		end
		if spec.IsEven then
			for index in spots do
				local share = (index - 1) / (last - 1)
				heights[index] = heights[1] + (heights[last] - heights[1]) * share
			end
		end
		for _ = 1, if spec.IsEven then 0 else PASSES do
			local evened = table.clone(heights)
			for index = 2, last - 1 do
				evened[index] = (heights[index - 1] + heights[index] + heights[index + 1]) / 3
			end
			if spec.IsClosed then
				evened[1] = (heights[last - 1] + heights[1] + heights[2]) / 3
				evened[last] = evened[1]
			end
			heights = evened
		end
		local points = {}
		for index, spot in spots do
			points[index] = Vector3.new(spot.X, heights[index], spot.Y)
		end
		table.insert(paths, {
			Spec = spec,
			Road = {
				Name = spec.Name,
				Class = "Local" :: WorldRoads.RoadClass,
				Half = spec.Width / 2,
				Walk = 0,
				Points = points,
				Sides = createSides(points),
				HasParking = false,
			},
		})
	end
	return paths
end

--[[
	The ground to level under paths before the terrain is written.
]]
function Module.getGradedLines(paths: { Path }): { WorldTerrain.GradedLine }
	const STRIDE, SHOULDER = 2, 3
	local lines = {}
	for _, path in paths do
		-- Bare ground is drawn lumpier than grass, which would bury a path set
		-- close to it. Ground beside stairs stays near enough to step across.
		local isRough = path.Spec.Surface.Material == Enum.Material.Ground
		local below = if path.Spec.IsSteps then 0.7 elseif isRough then 1.5 else 1
		local points = path.Road.Points
		for index = 1, #points - 1, STRIDE do
			table.insert(lines, {
				From = points[index] - Vector3.yAxis * below,
				To = points[math.min(index + STRIDE, #points)] - Vector3.yAxis * below,
				Reach = path.Spec.Width / 2 + SHOULDER,
			})
		end
	end
	return lines
end

local function laySteps(path: Path, parent: Instance)
	const RISE = 0.9
	local points = path.Road.Points
	local from, to = points[1], points[#points]
	local count = math.ceil(math.abs(to.Y - from.Y) / RISE)
	local along = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	for index = 1, count do
		local foot = from:Lerp(to, (index - 0.5) / count)
		local top = math.max(from:Lerp(to, index / count).Y, from:Lerp(to, (index - 1) / count).Y)
		local tread = WorldRoads.createBox(
			"Step",
			Vector3.new(path.Spec.Width, 3, along.Magnitude / count + 0.05),
			CFrame.lookAlong(Vector3.new(foot.X, top - 1.5, foot.Z), along),
			path.Spec.Surface.Color
		)
		tread.Material = path.Spec.Surface.Material
		tread.Parent = parent
	end
end

--[[
	Lays the paths. A later one sits a hair lower, so that crossings don't flicker.
]]
function Module.layPaths(paths: { Path }, parent: Instance)
	const THICKNESS, DROP = 3, 0.03
	for order, path in paths do
		local model = Instance.new("Model")
		model.Name = path.Spec.Name
		model.Parent = parent
		if path.Spec.IsSteps then
			laySteps(path, model)
			continue
		end
		WorldRoads.layStrip(path.Road, {
			Name = "Path",
			Lateral = 0,
			Width = path.Spec.Width,
			Thickness = THICKNESS,
			Rise = -order * DROP,
			Color = path.Spec.Surface.Color,
			Material = path.Spec.Surface.Material,
		}, model)
	end
end

--[[
	The distance from a spot to the nearest path's edge, negative on the path, and
	the path's height there.
]]
function Module.getPath(paths: { Path }, spot: Vector2): (number, number)
	local nearest, height = math.huge, 0
	for _, path in paths do
		for _, point in path.Road.Points do
			local distance = (Vector2.new(point.X, point.Z) - spot).Magnitude - path.Spec.Width / 2
			if distance < nearest then
				nearest, height = distance, point.Y
			end
		end
	end
	return nearest, height
end

--[[
	Whether nothing is built at this foot, and every path is at least gap away.
]]
function Module.isOpen(paths: { Path }, foot: Vector3, gap: number): boolean
	return Module.getPath(paths, Vector2.new(foot.X, foot.Z)) >= gap - 2
		and WorldStreetscape.isEmpty(foot + Vector3.yAxis * 7, Vector3.new(gap, 11, gap))
end

--[[
	A site whose floor clears the ground under it. degrees turns its front: 0 faces
	north, 90 west, 180 south, and -90 east.
]]
function Module.createSite(
	field: Field,
	name: string,
	x: number,
	z: number,
	degrees: number,
	size: Vector2
): Site
	local frame = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(degrees), 0)
	local lowest, highest = math.huge, -math.huge
	for right = -0.5, 0.5, 0.25 do
		for back = -0.5, 0.5, 0.25 do
			local corner = frame * Vector3.new(right * size.X, 0, back * size.Y)
			local height = field.GetHeight(corner.X, corner.Z)
			lowest, highest = math.min(lowest, height), math.max(highest, height)
		end
	end
	local floorY = highest + 0.5
	local site = WorldHarbor.createSite(name, frame + Vector3.yAxis * floorY)
	site.Width, site.Depth = size.X, size.Y
	site.Base = floorY - lowest + 3
	return site
end

--[[
	The same site, with its gap and drop measured from the front wall at x straight
	out to the first path.
]]
function Module.reachPath(site: Site, paths: { Path }, x: number): Site
	const FARTHEST = 120
	local view = table.clone(site)
	for distance = 0, FARTHEST do
		local spot = site.Frame * Vector3.new(x, 0, -site.Depth / 2 - distance)
		local edge, height = Module.getPath(paths, Vector2.new(spot.X, spot.Z))
		if edge < 0 then
			view.Gap = distance + 2
			view.WalkDrop = site.Frame.Y - height
			break
		end
	end
	return view
end

--[[
	An unseen box that says what a place is meant for, for gameplay added later.
]]
function Module.markZone(
	parent: Instance,
	name: string,
	purpose: string,
	center: Vector3,
	size: Vector3
)
	local zone = WorldRoads.createBox("ActivityZone", size, CFrame.new(center), NAVY)
	zone.Transparency = 1
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.CastShadow = false
	zone:SetAttribute("Zone", name)
	zone:SetAttribute("ReservedFor", purpose)
	zone.Parent = parent
end

-- A box laid from one point to another, with its top on the line between them.
function Module.beam(
	site: Site,
	name: string,
	from: Vector3,
	to: Vector3,
	width: number,
	thickness: number,
	color: Color3,
	material: Enum.Material?
): Part
	local part = box(
		site,
		name,
		Vector3.zero,
		Vector3.new(width, thickness, (to - from).Magnitude + 0.2),
		color,
		material
	)
	part.CFrame = site.Frame
		* CFrame.lookAt(from:Lerp(to, 0.5), to)
		* CFrame.new(0, -thickness / 2, 0)
	return part
end
local beam = Module.beam

--[[
	A handrail on posts, along the line between two points at deck height.
]]
function Module.handrail(site: Site, from: Vector3, to: Vector3, color: Color3)
	const HEIGHT, POST_GAP = 3.4, 10
	local up = Vector3.yAxis
	local wood = Enum.Material.Wood
	local pieces = {
		beam(site, "Handrail", from + up * HEIGHT, to + up * HEIGHT, 0.5, 0.4, color, wood),
		beam(site, "Handrail", from + up * 1.9, to + up * 1.9, 0.3, 0.3, color, wood),
	}
	local count = math.max(math.round((to - from).Magnitude / POST_GAP), 1)
	for index = 0, count do
		local foot = from:Lerp(to, index / count)
		local size = Vector3.new(0.5, HEIGHT, 0.5)
		table.insert(pieces, box(site, "RailPost", foot + up * 1.7, size, color, wood))
	end
	for _, piece in pieces do
		piece.CanCollide = false
	end
	-- One smooth panel stops players, who would catch on the separate posts.
	local panel = beam(site, "RailPanel", from + up * HEIGHT, to + up * HEIGHT, 0.5, HEIGHT, color)
	panel.Transparency = 1
	panel.CastShadow = false
end

--[[
	A wooden dock out from the shore, with boats tied alongside, open berths, a gate,
	and a ramp for swimmers. Measured in its own frame, where +X leads out to sea.
]]
function Module.buildLanding(spec: Landing, parent: Instance, spawns: Instance): Site
	const PILE_GAP = 20
	local out = spec.Out.Unit
	local deckY = spec.DeckY or 4.4
	local frame = CFrame.fromMatrix(Vector3.new(spec.Foot.X, 0, spec.Foot.Z), out, Vector3.yAxis)
	local site = WorldHarbor.createSite(spec.Name, frame)
	local half = spec.Width / 2
	local foot = Vector3.new(0, spec.Foot.Y, 0)
	local low = Vector3.new(spec.Ramp, deckY, 0)
	local tip = Vector3.new(spec.Length, deckY, 0)
	WorldSeaside.clearSlope(frame * foot, frame * low, spec.Width)
	WorldSeaside.clearSlope(frame * low, frame * tip, spec.Width)
	WorldHarbor.layDeck(site, foot, low, spec.Width)
	WorldHarbor.layDeck(site, low, tip, spec.Width)
	for x = spec.Ramp, spec.Length - 2, PILE_GAP do
		for _, side in { -1, 1 } do
			WorldHarbor.buildPile(site, x, side * (half + 1), deckY + 2)
		end
	end
	for _, side in { -1, 1 } do
		local edge = Vector3.new(0, 0, side * (half - 0.4))
		Module.handrail(site, foot:Lerp(low, 0.1) + edge, low + edge, POST)
	end
	local reach = half
	if spec.Head then
		reach = spec.Head / 2
		local cross = Vector3.new(spec.Length + 7, deckY, 0)
		WorldHarbor.layDeck(site, cross - Vector3.zAxis * reach, cross + Vector3.zAxis * reach, 14)
		for _, side in { -1, 1 } do
			WorldHarbor.buildPile(site, spec.Length + 1, side * (reach + 0.8), deckY + 2)
			WorldHarbor.buildPile(site, spec.Length + 13, side * (reach + 0.8), deckY + 2)
			Module.put(site, "Bench", cross + Vector3.new(0, 0, side * (reach - 6)), 90)
		end
	end
	local edge = if spec.Head then spec.Length + 14 else spec.Length
	WorldHarbor.buildSwimRamp(site, Vector3.new(edge - 0.3, deckY, -reach + 4))
	for x = spec.Ramp + 8, spec.Length, 46 do
		Module.put(site, "StreetLight", Vector3.new(x, deckY, -half + 1), 180)
	end
	if spec.Front and spec.Back then
		for _, side in { -1, 1 } do
			local post = Vector3.new(0, spec.Foot.Y + 6, side * (half + 1))
			box(site, "GatePost", post, Vector3.new(1.2, 13, 1.2), CREAM)
		end
		local gate = table.clone(site)
		gate.Frame = frame * CFrame.lookAlong(Vector3.new(0, spec.Foot.Y + 11, 0), -Vector3.xAxis)
		local board = Vector2.new(spec.Width + 3, 3)
		WorldArchitecture.sign(gate, spec.Front, Vector3.zero, board, NAVY, CREAM)
		WorldArchitecture.sign(gate, spec.Back, Vector3.zAxis * 0.5, board, NAVY, CREAM, true)
	end
	for _, boat in spec.Boats do
		local z = boat.Side * (half + boat.Beam / 2 + 2)
		local berth = frame * CFrame.new(boat.At, 0, z) * CFrame.Angles(0, -math.pi / 2, 0)
		if boat.Prop then
			local offset = CFrame.new(boat.At, 0, z) * CFrame.Angles(0, -math.pi / 2, 0)
			Module.put(site, boat.Prop, offset.Position, -90)
		else
			local size = Vector2.new(boat.Beam, boat.Length)
			WorldHarbor.markSpawn(berth, boat.Class or "Small", size, spawns)
		end
	end
	site.Model.Parent = parent
	return site
end

--[[
	A rock from the plant set. Its foot is sunk a little into the ground.
]]
function Module.boulder(position: Vector3, scale: number, random: Random, parent: Instance)
	local boulder = script.Parent.Plants.Boulder:Clone()
	boulder:ScaleTo(scale)
	boulder:PivotTo(
		CFrame.new(position - Vector3.yAxis * 5 * scale)
			* CFrame.Angles(0, random:NextNumber(0, 2 * math.pi), 0)
	)
	for _, part in boulder:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanTouch = false
		end
	end
	boulder.Parent = parent
end

--[[
	The point on an island's shore in this direction from its middle, where the
	ground reaches the given height.
]]
function Module.findShore(
	field: Field,
	center: Vector2,
	radius: number,
	angle: number,
	height: number
): Vector2
	const STEP = 4
	local direction = Vector2.new(math.cos(angle), math.sin(angle))
	for reach = radius * 1.5, 0, -STEP do
		local spot = center + direction * reach
		if field.GetHeight(spot.X, spot.Y) >= height then
			return spot
		end
	end
	return center
end

--[[
	Rocks around an island's waterline, except where skip says the shore stays open.
]]
function Module.lineShore(
	field: Field,
	center: Vector2,
	radius: number,
	gap: number,
	scales: NumberRange,
	skip: (spot: Vector2) -> boolean,
	random: Random,
	parent: Instance
)
	local angle = 0
	while angle < 2 * math.pi do
		local spot = Module.findShore(field, center, radius, angle, 1)
		angle += gap / math.max((spot - center).Magnitude, 60) * random:NextNumber(0.7, 1.3)
		if skip(spot) then
			continue
		end
		local scale = random:NextNumber(scales.Min, scales.Max)
		local foot = Vector3.new(
			spot.X + random:NextNumber(-5, 5),
			math.max(field.GetHeight(spot.X, spot.Y), SEABED_ROCK),
			spot.Y + random:NextNumber(-5, 5)
		)
		local size = Vector3.one * 20 * scale
		if WorldStreetscape.isEmpty(foot + Vector3.yAxis * size.Y / 2, size) then
			Module.boulder(foot, scale, random, parent)
		end
	end
end

--[[
	Plants a number of things at random over an oval, where the ground is at least
	lowest high and clear of paths. Nothing already built is within room studs.
]]
function Module.scatter(
	field: Field,
	paths: { Path },
	center: Vector2,
	radii: Vector2,
	count: number,
	lowest: number,
	room: number,
	plant: (foot: Vector3) -> (),
	random: Random
)
	const TRIES, PATH_GAP = 6, 4
	local planted = 0
	for _ = 1, count * TRIES do
		if planted >= count then
			return
		end
		local angle, reach = random:NextNumber(0, 2 * math.pi), math.sqrt(random:NextNumber())
		local x = center.X + math.cos(angle) * radii.X * reach
		local z = center.Y + math.sin(angle) * radii.Y * reach
		local height = field.GetHeight(x, z)
		if height < lowest or Module.getPath(paths, Vector2.new(x, z)) < PATH_GAP then
			continue
		end
		local foot = Vector3.new(x, height - 0.3, z)
		-- Tall enough to keep trees from growing up through a bridge.
		if WorldStreetscape.isEmpty(foot + Vector3.yAxis * 11, Vector3.new(room, 20, room)) then
			plant(foot)
			planted += 1
		end
	end
end

--[[
	Low lamps and benches along a path, on alternate sides.
]]
function Module.furnishPath(path: Path, spacing: number, parent: Instance)
	const STEP = 6
	local site = WorldHarbor.createSite(`{path.Spec.Name}Furniture`)
	local stride = math.max(math.round(spacing / STEP), 2)
	local side = 1
	for index = stride // 2 + 1, #path.Road.Points - 2, stride do
		local point, right = path.Road.Points[index], path.Road.Sides[index] * side
		local foot = point + right * (path.Spec.Width / 2 + 3.2)
		side = -side
		-- Where paths meet, this path's edge can be the middle of another.
		local ground = workspace:Raycast(foot + Vector3.yAxis * 6, Vector3.yAxis * -12)
		local isOnPath = ground ~= nil and ground.Instance.Name == "Path"
		local isEmpty = WorldStreetscape.isEmpty(foot + Vector3.yAxis * 6, Vector3.new(4, 9, 4))
		if isEmpty and not isOnPath then
			local facing = CFrame.lookAlong(foot - Vector3.yAxis * 0.4, -right)
			Module.placeAt(site, "StreetLight", facing)
		end
	end
	site.Model.Parent = parent
end

function Module.placeAt(site: Site, name: string, cframe: CFrame): Model
	local position = cframe.Position
	local _, turn = cframe:ToOrientation()
	return Module.put(site, name, position, math.deg(turn))
end

--[[
	A few shrubs in a loose clump.
]]
function Module.clump(foot: Vector3, names: { string }, random: Random, parent: Instance)
	for _ = 1, random:NextInteger(2, 4) do
		local offset = Vector3.new(random:NextNumber(-5, 5), -0.2, random:NextNumber(-5, 5))
		local name = names[random:NextInteger(1, #names)]
		WorldPlants.plant(name, foot + offset, random:NextNumber(0.7, 1.2), random, parent)
	end
end

export type Lot = { Center: Vector2, Degrees: number }
-- Ground already promised to something: x, z, and a radius.
export type Taken = { Vector3 }

-- The turn that faces a site's front along a direction.
function Module.getDegrees(facing: Vector3): number
	return math.deg(math.atan2(-facing.X, -facing.Z))
end

--[[
	Lots along both sides of a path for buildings of this size, clear of every path
	and of taken ground, which they are added to.
]]
function Module.findLots(
	field: Field,
	paths: { Path },
	path: Path,
	size: Vector2,
	setback: number,
	lowest: number,
	taken: Taken
): { Lot }
	const PATH_GAP, MAX_SPREAD = 4, 7
	local lots = {}
	local radius = size.Magnitude / 2
	local function isOpen(center: Vector2, out: Vector2): boolean
		for _, circle in taken do
			if (Vector2.new(circle.X, circle.Y) - center).Magnitude < circle.Z + radius then
				return false
			end
		end
		local right = Vector2.new(-out.Y, out.X)
		local low, high = math.huge, -math.huge
		for x = -0.5, 0.5, 0.25 do
			for z = -0.5, 0.5, 0.25 do
				local spot = center + right * x * size.X + out * z * size.Y
				if Module.getPath(paths, spot) < PATH_GAP then
					return false
				end
				local height = field.GetHeight(spot.X, spot.Y)
				low, high = math.min(low, height), math.max(high, height)
			end
		end
		return low >= lowest and high - low <= MAX_SPREAD
	end
	for index, point in path.Road.Points do
		for _, side in { -1, 1 } do
			local outward = path.Road.Sides[index] * side
			local out = Vector2.new(outward.X, outward.Z).Unit
			local center = Vector2.new(point.X, point.Z)
				+ out * (path.Spec.Width / 2 + setback + size.Y / 2)
			if isOpen(center, out) then
				table.insert(taken, Vector3.new(center.X, center.Y, radius))
				table.insert(lots, { Center = center, Degrees = Module.getDegrees(-outward) })
			end
		end
	end
	return lots
end

--[[
	A home with a walk from its door to the path in front. It isn't parented until
	WorldSites.finish, so more can be added to its site first.
]]
function Module.buildHome(
	field: Field,
	paths: { Path },
	name: string,
	lot: Lot,
	size: Vector2,
	tier: WorldHouses.Tier,
	choice: number,
	random: Random
): (Site, WorldHouses.House)
	const STONE: WorldArchitecture.Surface = {
		Color = Color3.fromRGB(206, 198, 180),
		Material = Enum.Material.Cobblestone,
	}
	local site = Module.createSite(field, name, lot.Center.X, lot.Center.Y, lot.Degrees, size)
	local house = WorldHouses.build(site, tier, choice, random)
	WorldArchitecture.frontWalk(Module.reachPath(site, paths, house.DoorX), house.DoorX, 5, STONE)
	return site, house
end

Module.finish = WorldSites.finish

--[[
	Flat stones from one spot toward another, set into the ground.
]]
function Module.laySteppingStones(field: Field, from: Vector2, to: Vector2, parent: Instance)
	const GAP = 5
	for index = 0, (to - from).Magnitude // GAP do
		local spot = from + (to - from).Unit * index * GAP
		local center = Vector3.new(spot.X, field.GetHeight(spot.X, spot.Y), spot.Y)
		local stone = WorldRoads.createBox(
			"SteppingStone",
			Vector3.new(0.8, 4, 4),
			CFrame.new(center) * CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(206, 198, 180)
		)
		stone.Shape = Enum.PartType.Cylinder
		stone.Material = Enum.Material.Slate
		stone.Parent = parent
	end
end

-- Stands a prop on the ground at a spot on the map.
function Module.drop(site: Site, field: Field, name: string, x: number, z: number, degrees: number)
	return Module.put(site, name, Vector3.new(x, field.GetHeight(x, z), z), degrees)
end

--[[
	The first spot from here along a direction where the ground is this low.
]]
function Module.findEdge(field: Field, from: Vector2, outward: Vector3, height: number): Vector2
	const FARTHEST = 160
	local out = Vector2.new(outward.X, outward.Z).Unit
	for reach = 0, FARTHEST, 2 do
		local spot = from + out * reach
		if field.GetHeight(spot.X, spot.Y) <= height then
			return spot
		end
	end
	return from
end

--[[
	A private dock from a shore yard out to deep water. Nothing is built where the
	water is too far or too shallow.
]]
function Module.buildHomeDock(field: Field, from: Vector2, outward: Vector3, parent: Instance)
	const FARTHEST, BERTH, WIDTH, DECK_Y = 260, 40, 7, 5
	local out = Vector2.new(outward.X, outward.Z).Unit
	local wet, deep = nil :: number?, nil :: number?
	for reach = 10, FARTHEST, 2 do
		local point = from + out * reach
		local height = field.GetHeight(point.X, point.Y)
		if height < 0 and not wet then
			wet = reach
		elseif height < -8 and not deep then
			deep = reach
		end
	end
	if not wet or not deep then
		return
	end
	local origin = Vector3.new(from.X, 0, from.Y)
	local frame = CFrame.fromMatrix(origin, outward, Vector3.yAxis)
	local start = Vector3.new(0, field.GetHeight(from.X, from.Y) + 0.8, 0)
	WorldSeaside.clearSlope(frame * start, frame * Vector3.new(wet, DECK_Y, 0), WIDTH)
	WorldHarbor.buildPrivateDock(start, wet, deep + BERTH, parent, frame)
end

--[[
	A raised plank walk through the points, which are at deck height, with a round
	landing at each one. Walks that meet should share a point.
]]
function Module.buildBoardwalk(
	name: string,
	points: { Vector3 },
	width: number,
	hasRails: boolean,
	parent: Instance
): Site
	const PLANKS = Color3.fromRGB(152, 122, 90)
	const POST_GAP, POST_DEPTH = 16, 22
	local planks = Enum.Material.WoodPlanks
	local site = WorldHarbor.createSite(name)
	local function stand(foot: Vector3)
		local center = foot - Vector3.yAxis * (POST_DEPTH / 2 + 0.5)
		WorldArchitecture.cylinder(
			site,
			"WalkPost",
			center,
			POST_DEPTH,
			1,
			POST,
			Enum.Material.Wood
		)
	end
	for index, point in points do
		local landing = point - Vector3.yAxis * 0.47
		WorldArchitecture.cylinder(site, "Landing", landing, 1, width * 1.5, PLANKS, planks)
		stand(point)
		local after = points[index + 1]
		if not after then
			continue
		end
		-- Slopes run from landing to landing, which leaves no lip to trip on.
		local inner = Vector3.new(after.X - point.X, 0, after.Z - point.Z).Unit * width / 2
		local from, to = point + inner, after - inner
		beam(site, "Boardwalk", from, to, width, 1, PLANKS, planks)
		local along = (to - from).Unit
		local right = along:Cross(Vector3.yAxis).Unit * (width / 2 - 0.3)
		local length = (after - point).Magnitude
		local count = math.max(length // POST_GAP, 1)
		for step = 1, count - 1 do
			for _, side in { -1, 1 } do
				stand(point:Lerp(after, step / count) + right * side)
			end
		end
		local inset = along * width * 0.1
		if hasRails and length > width * 2 then
			for _, side in { -1, 1 } do
				local edge = right * side
				Module.handrail(site, from + inset + edge, to - inset + edge, POST)
			end
		end
	end
	site.Model.Parent = parent
	return site
end

return Module

--!strict

-- The cars that drive around near the player. They keep to their lane, stop at red lights
-- and for whoever is in front of them, and give way to a player who drives into them.

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const CityLifeCatalog = require("./CityLifeCatalog")
const RoadGraph = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PoliceSystem/Implementation/RoadGraph"
)
const Scene = require("./Scene")
const SignalClock = require("../SystemPackage/SignalClock")

type Node = RoadGraph.Node
type Car = {
	Part: BasePart,
	Headlight: SpotLight,
	-- From the ground to the middle of the part.
	Height: number,
	HalfLength: number,
	From: Node,
	To: Node,
	Next: Node,
	Position: Vector3,
	Heading: Vector3,
	Slope: number,
	GroundY: number,
	NextLookAt: number,
	-- What is in front lets it go this fast.
	Limit: number,
	Speed: number,
	BlockedFor: number,
	IgnoresCarsUntil: number,
	StoodFor: number,
	LeavingFor: number?,
}

const FLAT = Vector3.new(1, 0, 1)
const SPAWN_NEAR, SPAWN_FAR, LOSE_DISTANCE = 130, 330, 400
const HIDDEN_DISTANCE = 220
const CAR_GAP = 45
const SPAWN_HIGH, SPAWN_LOW = 16, 2
const CLIMB = 5
const LOOK_SECONDS = 0.12
const ACCELERATION, BRAKING = 14, 45
-- How far beside a car's middle something is still in its way.
const SIDE_ROOM = 5
-- From the front of a car to what it stops for.
const GAP = 5
-- Two cars that wait for each other move on after this long.
const MAX_BLOCKED, IGNORE_SECONDS = 4, 4
const MAX_STOOD = 30
const LEAVE_SECONDS = 0.3
-- How far ahead of a car a signal's pole can be when it stops for it.
const SIGNAL_NEAR, SIGNAL_FAR = 4, 60
const SIGNAL_SIDE = 45

local Module = {}

local nodes = {} :: { Node }
local cars = {} :: { Car }
local signals = {} :: { { Position: Vector3, Heading: Vector3 } }
local random = Random.new()

function Module.setNodes(newNodes: { Node })
	nodes = newNodes
end

-- The traffic signals near the player, by where the traffic they are for drives to.
function Module.setSignals(newSignals: { { Position: Vector3, Heading: Vector3 } })
	signals = newSignals
end

local function getWidth(node: Node): number
	return math.round(node.Lane * 4)
end

local function getWay(from: Node, to: Node): Vector3
	local way = (to.Position - from.Position) * FLAT
	return if way.Magnitude > 0.1 then way.Unit else Vector3.zero
end

-- Where the lane is at a node, for a car that comes from one and goes to another.
local function getLanePlace(from: Node, at: Node, to: Node): Vector3
	local way = getWay(from, at) + getWay(at, to)
	if way.Magnitude < 0.1 then
		return at.Position
	end
	local direction = way.Unit
	local lane = CityLifeCatalog.Lanes[getWidth(at)] or at.Lane
	return at.Position + Vector3.new(-direction.Z, 0, direction.X) * lane
end

local function chooseNext(from: Node, at: Node): Node?
	local heading = getWay(from, at)
	local choices, total = {} :: { { Node: Node, Weight: number } }, 0
	for _, node in at.Links do
		local way = (node.Position - at.Position) * FLAT
		-- Streets join at several points of a crossing. The closest ones lead nowhere.
		if node == from or way.Magnitude < 12 then
			continue
		end
		local straight = way.Unit:Dot(heading)
		if straight < -0.1 then
			continue
		end
		local weight = if straight > 0.85 then 3 else 1
		total += weight
		table.insert(choices, { Node = node, Weight = weight })
	end
	local pick = random:NextNumber(0, total)
	for _, choice in choices do
		pick -= choice.Weight
		if pick <= 0 then
			return choice.Node
		end
	end
	-- Turns around where the street ends.
	return if #at.Links == 1 and heading ~= Vector3.zero then from else nil
end

local function remove(index: number)
	cars[index].Part:Destroy()
	table.remove(cars, index)
end

local function spawn(scene: Scene.Scene)
	local from = nodes[random:NextInteger(1, #nodes)]
	local distance = ((from.Position - scene.Eye) * FLAT).Magnitude
	if distance < SPAWN_NEAR or distance > SPAWN_FAR or #from.Links == 0 then
		return
	end
	local to = from.Links[random:NextInteger(1, #from.Links)]
	local heading = getWay(from, to)
	local following = chooseNext(from, to)
	if heading == Vector3.zero or not following then
		return
	end
	local place = getLanePlace(from, from, to)
	for _, movers in { scene.Traffic, scene.Vehicles } do
		for _, mover in movers do
			if ((mover.Position - place) * FLAT).Magnitude < CAR_GAP then
				return
			end
		end
	end
	local hit = Scene.findGround(place, SPAWN_HIGH, SPAWN_LOW)
	if not hit or hit.Normal.Y < 0.9 then
		return
	end
	if distance < HIDDEN_DISTANCE and Scene.isOnScreen(hit.Position) then
		return
	end
	local folder = ReplicatedStorage:FindFirstChild(CityLifeCatalog.VehicleFolder)
	local names = scene.Area.Vehicles
	local template = folder and folder:FindFirstChild(names[random:NextInteger(1, #names)])
	local mesh = template and template:FindFirstChildWhichIsA("BasePart", true)
	if not mesh then
		return
	end
	local part = mesh:Clone()
	part.Name = "TrafficCar"
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	-- Lamps of traffic only light the road, without shadows, so that many are cheap.
	local headlight = Instance.new("SpotLight")
	headlight.Face = Enum.NormalId.Front
	headlight.Range, headlight.Angle, headlight.Brightness = 42, 70, 2.5
	headlight.Color = Color3.fromRGB(255, 240, 210)
	headlight.Enabled = scene.IsNight
	headlight.Parent = part
	local car: Car = {
		Part = part,
		Headlight = headlight,
		Height = part.Size.Y / 2,
		HalfLength = part.Size.Z / 2,
		From = from,
		To = to,
		Next = following,
		Position = hit.Position,
		Heading = heading,
		Slope = 0,
		GroundY = hit.Position.Y,
		NextLookAt = 0,
		Limit = math.huge,
		Speed = 15,
		BlockedFor = 0,
		IgnoresCarsUntil = 0,
		StoodFor = 0,
		LeavingFor = nil,
	}
	part.CFrame = CFrame.lookAlong(hit.Position + Vector3.yAxis * car.Height, heading)
	part.Parent = workspace
	table.insert(cars, car)
	table.insert(scene.Traffic, { Position = hit.Position, Speed = car.Speed })
end

-- Brings in the cars that are missing, and lets those go that are far away.
function Module.populate(scene: Scene.Scene)
	local counts = scene.Area.Cars
	local wanted = math.round((if scene.IsNight then counts.Night else counts.Day) * scene.Share)
	for index = #cars, 1, -1 do
		local car = cars[index]
		local distance = (car.Position - scene.Eye).Magnitude
		local isSpare = #cars > wanted
			and (distance > HIDDEN_DISTANCE or not Scene.isOnScreen(car.Position))
		if distance > LOSE_DISTANCE or isSpare then
			remove(index)
		end
	end
	if #nodes == 0 then
		return
	end
	local most = math.min(wanted, #cars + 2)
	for _ = 1, 200 do
		if #cars >= most then
			break
		end
		spawn(scene)
	end
end

-- How far in front of the car a place is, or nil when it isn't in the way.
local function getGap(car: Car, place: Vector3): number?
	local offset = place - car.Position
	if math.abs(offset.Y) > 8 then
		return nil
	end
	local ahead = offset:Dot(car.Heading)
	local beside = offset:Dot(Vector3.new(-car.Heading.Z, 0, car.Heading.X))
	if ahead <= 0 or ahead > 70 or math.abs(beside) > SIDE_ROOM then
		return nil
	end
	return ahead - car.HalfLength - GAP
end

-- Whether someone stands against the car, or on it.
local function isTouching(car: Car, place: Vector3): boolean
	local offset, size = car.Part.CFrame:PointToObjectSpace(place):Abs(), car.Part.Size / 2
	return offset.X < size.X + 1.5 and offset.Y < size.Y + 4 and offset.Z < size.Z + 1.5
end

-- The distance this car can still drive, and whether another car ends it.
local function findRoom(car: Car, scene: Scene.Scene, now: number): (number, boolean)
	local room, isCar = math.huge, false
	for _, places in { scene.Players, scene.Citizens } do
		for _, place in places do
			local gap = getGap(car, place)
			if gap and gap < room then
				room, isCar = gap, false
			end
		end
	end
	for _, place in scene.Players do
		if isTouching(car, place) then
			return 0, false
		end
	end
	for _, vehicle in scene.Vehicles do
		-- Half of the other car's length.
		local gap = getGap(car, vehicle.Position)
		if gap and gap - 9 < room then
			room, isCar = gap - 9, false
		end
	end
	for _, other in cars do
		-- Only cars that cross its way can be in a deadlock. Those ahead are in the same line.
		local isIgnored = now < car.IgnoresCarsUntil and other.Heading:Dot(car.Heading) < 0.7
		local gap = if other ~= car and not isIgnored then getGap(car, other.Position) else nil
		if gap and gap - other.HalfLength < room then
			room, isCar = gap - other.HalfLength, true
		end
	end
	local serverTime = workspace:GetServerTimeNow()
	for _, signal in signals do
		if signal.Heading:Dot(car.Heading) < 0.85 then
			continue
		end
		local offset = (signal.Position - car.Position) * FLAT
		local ahead = offset:Dot(car.Heading) - car.HalfLength
		local beside = offset:Dot(Vector3.new(-car.Heading.Z, 0, car.Heading.X))
		-- The pole stands past the stop line, to the right of the street.
		if
			ahead < SIGNAL_NEAR
			or ahead > SIGNAL_FAR
			or beside < 0
			or beside > SIGNAL_SIDE
			or SignalClock.getLight(serverTime, signal.Heading) == "Green"
		then
			continue
		end
		local stop = ahead - SIGNAL_NEAR - GAP
		-- Too close to stop in time, so it drives on.
		if stop > car.Speed * car.Speed / (2 * BRAKING) - 2 and stop < room then
			room, isCar = stop, false
		end
	end
	return room, isCar
end

-- Notices what is around the car. Returns false when it can't stay here.
local function look(car: Car, scene: Scene.Scene, now: number): boolean
	local room, isCar = findRoom(car, scene, now)
	car.Limit = math.sqrt(math.max(0, 2 * BRAKING * 0.5 * (room - 1)))
	if isCar and car.Speed < 2 then
		car.BlockedFor += LOOK_SECONDS
		if car.BlockedFor > MAX_BLOCKED then
			car.BlockedFor, car.IgnoresCarsUntil = 0, now + IGNORE_SECONDS
		end
	else
		car.BlockedFor = 0
	end
	car.StoodFor = if car.Speed < 0.5 then car.StoodFor + LOOK_SECONDS else 0
	-- Something has blocked the lane for longer than any red light.
	if car.StoodFor > MAX_STOOD and not Scene.isOnScreen(car.Position) then
		return false
	end
	car.Headlight.Enabled = scene.IsNight
	local reach = car.Heading * car.HalfLength * 0.6
	local y = car.Position.Y
	local front = Scene.findGround(car.Position + reach, y + CLIMB, y - CLIMB)
	local back = Scene.findGround(car.Position - reach, y + CLIMB, y - CLIMB)
	if not front or not back then
		return false
	end
	car.GroundY = (front.Position.Y + back.Position.Y) / 2
	car.Slope = (front.Position.Y - back.Position.Y) / (2 * reach.Magnitude)
	return true
end

local function drive(car: Car, seconds: number)
	local goal = getLanePlace(car.From, car.To, car.Next)
	local way = (goal - car.Position) * FLAT
	if way.Magnitude < 9 or way:Dot(getWay(car.From, car.To)) < 0 then
		local following = chooseNext(car.To, car.Next)
		if following then
			car.From, car.To, car.Next = car.To, car.Next, following
		else
			-- No way leads on from here.
			car.LeavingFor = 0
			return
		end
		goal = getLanePlace(car.From, car.To, car.Next)
		way = (goal - car.Position) * FLAT
	end
	local right = Vector3.new(-car.Heading.Z, 0, car.Heading.X)
	local angle = math.atan2(way:Dot(right), way:Dot(car.Heading))
	local later = math.abs(getWay(car.From, car.To):Angle(getWay(car.To, car.Next)))
	local nearness = math.clamp(1.6 - way.Magnitude / 25, 0, 1)
	local sharpness = math.clamp(math.max(math.abs(angle), later * nearness) / 1.2, 0, 1)
	local cruise = CityLifeCatalog.Speeds[getWidth(car.To)] or 20
	local wanted = math.min(math.lerp(cruise, 10, sharpness), car.Limit)
	local change = (if wanted > car.Speed then ACCELERATION else BRAKING) * seconds
	car.Speed += math.clamp(wanted - car.Speed, -change, change)
	-- It can't turn on the spot.
	local turn = math.clamp(angle, -car.Speed * seconds / 11, car.Speed * seconds / 11)
	car.Heading = (CFrame.Angles(0, -turn, 0) * car.Heading).Unit
	car.Position += car.Heading * car.Speed * seconds
end

local function isHit(car: Car, scene: Scene.Scene): boolean
	for _, vehicle in scene.Vehicles do
		local offset = vehicle.Position - car.Position
		if vehicle.Speed > 3 and offset.Magnitude < car.HalfLength + 4 then
			return true
		end
	end
	return false
end

-- Whether people can bump into the car, which takes that it stands still and nobody is inside.
local function canBeSolid(car: Car, scene: Scene.Scene): boolean
	if car.Speed > 0.5 then
		return false
	end
	for _, place in scene.Players do
		if isTouching(car, place) then
			return car.Part.CanCollide
		end
	end
	return true
end

-- Moves every car. Seconds is the time since the last call.
function Module.step(seconds: number, scene: Scene.Scene)
	local now = os.clock()
	local parts, frames = {} :: { BasePart }, {} :: { CFrame }
	table.clear(scene.Traffic)
	for index = #cars, 1, -1 do
		local car = cars[index]
		local leavingFor = car.LeavingFor
		if leavingFor then
			if leavingFor >= LEAVE_SECONDS then
				remove(index)
			else
				car.LeavingFor = leavingFor + seconds
				car.Part.CanCollide = false
				car.Part.Transparency = math.min(1, leavingFor / LEAVE_SECONDS)
			end
			continue
		end
		if isHit(car, scene) then
			car.LeavingFor = 0
			continue
		end
		if now >= car.NextLookAt then
			car.NextLookAt = now + LOOK_SECONDS
			if not look(car, scene, now) then
				car.LeavingFor = 0
				continue
			end
			car.Part.CanCollide = canBeSolid(car, scene)
		end
		drive(car, seconds)
		local y = math.lerp(car.Position.Y, car.GroundY, math.min(1, seconds * 8))
		car.Position = Vector3.new(car.Position.X, y, car.Position.Z)
		table.insert(scene.Traffic, { Position = car.Position, Speed = car.Speed })
		table.insert(parts, car.Part)
		local up = Vector3.yAxis * car.Height
		local way = car.Heading + Vector3.yAxis * car.Slope
		table.insert(frames, CFrame.lookAlong(car.Position + up, way))
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

function Module.clear()
	for index = #cars, 1, -1 do
		remove(index)
	end
end

return Module

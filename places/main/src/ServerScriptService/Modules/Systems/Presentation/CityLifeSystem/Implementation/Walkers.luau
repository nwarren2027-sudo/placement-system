--!strict

-- The people who walk along the sidewalks near the player.

const People = require("./People")
const Scene = require("./Scene")
const WalkGraph = require("../SystemPackage/WalkGraph")

type Walker = {
	Person: People.Person,
	From: WalkGraph.Node,
	To: WalkGraph.Node,
	Position: Vector3,
	Facing: Vector3,
	Speed: number,
	-- Sideways from the line, so that people don't walk in one row.
	Offset: number,
	NextGroundAt: number,
	GroundY: number,
	WaitedFor: number,
	-- Nobody waits again until then, once they have waited long enough.
	GoesUntil: number,
}

const FLAT = Vector3.new(1, 0, 1)
const SPAWN_NEAR, SPAWN_FAR, LOSE_DISTANCE = 70, 190, 240
-- Nobody appears in plain view closer than this.
const HIDDEN_DISTANCE = 130
-- The ground that the city stands on, and how high streets and bridges rise over it.
const SPAWN_HIGH, SPAWN_LOW = 16, 2
const STEP_HEIGHT = 4
const GROUND_SECONDS = 0.2
const MAX_WAIT = { Player = 2.5, Crossing = 6 } :: { [string]: number }
const GO_SECONDS = 5
-- A longer way between two points of the sidewalk crosses a street.
const CROSSING_LENGTH = 16

local Module = {}

local nodes = {} :: { WalkGraph.Node }
local walkers = {} :: { Walker }
local random = Random.new()

function Module.setNodes(newNodes: { WalkGraph.Node })
	nodes = newNodes
end

local function getPlace(walker: Walker, node: WalkGraph.Node): Vector3
	local way = (walker.To.Position - walker.From.Position) * FLAT
	if way.Magnitude < 0.1 then
		return node.Position
	end
	return node.Position + Vector3.new(-way.Unit.Z, 0, way.Unit.X) * walker.Offset
end

local function spawn(scene: Scene.Scene)
	local start = nodes[random:NextInteger(1, #nodes)]
	local distance = ((start.Position - scene.Eye) * FLAT).Magnitude
	if distance < SPAWN_NEAR or distance > SPAWN_FAR or #start.Links == 0 then
		return
	end
	local hit = Scene.findGround(start.Position, SPAWN_HIGH, SPAWN_LOW)
	if not hit or hit.Instance.Name ~= "Sidewalk" then
		return
	end
	if distance < HIDDEN_DISTANCE and Scene.isOnScreen(hit.Position) then
		return
	end
	local looks = scene.Area.Looks
	local person = People.create(looks[random:NextInteger(1, #looks)], random)
	if not person then
		return
	end
	local to = start.Links[random:NextInteger(1, #start.Links)]
	local walker: Walker = {
		Person = person,
		From = start,
		To = to,
		Position = hit.Position,
		Facing = ((to.Position - start.Position) * FLAT).Unit,
		Speed = random:NextNumber(6.5, 9.5),
		Offset = random:NextNumber(-1.6, 1.6),
		NextGroundAt = 0,
		GroundY = hit.Position.Y,
		WaitedFor = 0,
		GoesUntil = 0,
	}
	local at = hit.Position + Vector3.yAxis * person.Height
	People.place(person, CFrame.lookAlong(at, walker.Facing))
	table.insert(walkers, walker)
end

-- Brings in the people that are missing, and lets those go that are far away.
function Module.populate(scene: Scene.Scene)
	local counts = scene.Area.Walkers
	local wanted = math.round((if scene.IsNight then counts.Night else counts.Day) * scene.Share)
	for index = #walkers, 1, -1 do
		local walker = walkers[index]
		local distance = (walker.Position - scene.Eye).Magnitude
		local isSpare = #walkers > wanted
			and (distance > HIDDEN_DISTANCE or not Scene.isOnScreen(walker.Position))
		if distance > LOSE_DISTANCE or isSpare then
			People.remove(walker.Person)
			table.remove(walkers, index)
		end
	end
	if #nodes == 0 then
		return
	end
	-- Most random points are too far away, so this tries many and makes two at most.
	local most = math.min(wanted, #walkers + 2)
	for _ = 1, 400 do
		if #walkers >= most then
			break
		end
		spawn(scene)
	end
end

local function chooseNext(walker: Walker): WalkGraph.Node
	local at, from = walker.To, walker.From
	local heading = ((at.Position - from.Position) * FLAT).Unit
	local choices, total = {} :: { { Node: WalkGraph.Node, Weight: number } }, 0
	for _, node in at.Links do
		local way = (node.Position - at.Position) * FLAT
		if node == from or way.Magnitude < 0.1 then
			continue
		end
		-- People mostly go on, often turn a corner, and seldom turn around.
		local weight = if way.Unit:Dot(heading) > 0.7 then 3 else 1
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
	return from
end

-- Why this walker stands still for now, or nil.
local function getReason(walker: Walker, scene: Scene.Scene, goal: Vector3): string?
	for _, place in scene.Players do
		local offset = (place - walker.Position) * FLAT
		if offset.Magnitude < 3.5 and offset:Dot(walker.Facing) > 0 then
			return "Player"
		end
	end
	local length = ((walker.To.Position - walker.From.Position) * FLAT).Magnitude
	local done = ((walker.Position - walker.From.Position) * FLAT).Magnitude
	if length > CROSSING_LENGTH and done < 4 then
		local middle = (walker.Position + goal) / 2
		for _, movers in { scene.Vehicles, scene.Traffic } do
			for _, mover in movers do
				if
					mover.Speed > 4
					and ((mover.Position - middle) * FLAT).Magnitude < length / 2 + 18
				then
					return "Crossing"
				end
			end
		end
	end
	return nil
end

local function isInDanger(walker: Walker, scene: Scene.Scene): boolean
	for _, vehicle in scene.Vehicles do
		if vehicle.Speed > 10 and (vehicle.Position - walker.Position).Magnitude < 9 then
			return true
		end
	end
	return false
end

-- Moves everyone. Seconds is the time since the last call.
function Module.step(seconds: number, scene: Scene.Scene)
	local now = os.clock()
	local parts, frames = {} :: { BasePart }, {} :: { CFrame }
	table.clear(scene.Citizens)
	for index = #walkers, 1, -1 do
		local walker = walkers[index]
		-- Out of a player's way before their car gets here.
		if isInDanger(walker, scene) then
			People.remove(walker.Person)
			table.remove(walkers, index)
			continue
		end
		local goal = getPlace(walker, walker.To)
		local way = (goal - walker.Position) * FLAT
		if way.Magnitude < 1 then
			walker.From, walker.To = walker.To, chooseNext(walker)
			goal = getPlace(walker, walker.To)
			way = (goal - walker.Position) * FLAT
		end
		local reason = if now >= walker.GoesUntil then getReason(walker, scene, goal) else nil
		if reason then
			walker.WaitedFor += seconds
			if walker.WaitedFor >= MAX_WAIT[reason] then
				walker.GoesUntil, walker.WaitedFor = now + GO_SECONDS, 0
			end
			People.animate(walker.Person, "Idle")
		else
			walker.WaitedFor = 0
			if way.Magnitude > 0.01 then
				local turn = math.min(1, seconds * 6)
				local facing = walker.Facing:Lerp(way.Unit, turn)
				walker.Facing = if facing.Magnitude > 0.1 then facing.Unit else way.Unit
				walker.Position += way.Unit * math.min(way.Magnitude, walker.Speed * seconds)
			end
			People.animate(walker.Person, "Walk", walker.Speed)
		end
		if now >= walker.NextGroundAt then
			walker.NextGroundAt = now + GROUND_SECONDS
			local y = walker.GroundY
			local hit = Scene.findGround(walker.Position, y + STEP_HEIGHT, y - STEP_HEIGHT)
			if not hit then
				People.remove(walker.Person)
				table.remove(walkers, index)
				continue
			end
			walker.GroundY = hit.Position.Y
		end
		local y = math.lerp(walker.Position.Y, walker.GroundY, math.min(1, seconds * 10))
		walker.Position = Vector3.new(walker.Position.X, y, walker.Position.Z)
		table.insert(scene.Citizens, walker.Position)
		table.insert(parts, walker.Person.Root)
		local at = walker.Position + Vector3.yAxis * walker.Person.Height
		table.insert(frames, CFrame.lookAlong(at, walker.Facing))
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

function Module.clear()
	for _, walker in walkers do
		People.remove(walker.Person)
	end
	table.clear(walkers)
end

return Module

--!strict

--[[
	The police on the streets. A unit is one cruiser with its officers: it drives to where
	its player was last seen, and the officers go on from there on foot. Everything they
	see goes to WantedServerService, which decides what it means.
]]

const CollectionService = game:GetService("CollectionService")
const PathfindingService = game:GetService("PathfindingService")
const Players = game:GetService("Players")

const MapData = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/Implementation/MapData"
)
const PoliceBuilder = require("./PoliceBuilder")
const PoliceCatalog = require("./PoliceCatalog")
const RoadGraph = require("./RoadGraph")
const VehiclePhysics = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/SystemPackage/VehiclePhysics"
)
const VehicleServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/SystemPackage/VehicleServerService"
)
const WantedServerService = require("../SystemPackage/WantedServerService")

type Route = { Points: { Vector3 }, Jumps: { boolean }, Index: number, NextAt: number }
type Officer = PoliceBuilder.Officer & { Route: Route, BlockedFor: number }
type Unit = {
	Target: Player,
	Cruiser: Model,
	Chassis: BasePart,
	Officers: { Officer },
	Route: Route,
	IsOnFoot: boolean,
	BlockedFor: number,
	BackUpUntil: number,
	HasBackedUp: boolean,
	-- Where its officers look around, from the place the player was last seen.
	CheckedPlace: Vector3,
	SearchOffset: Vector3,
	SearchUntil: number,
	LeavesAt: number?,
}

const TICK_SECONDS = 0.15
const FLAT = Vector3.new(1, 0, 1)
-- About 30 studs each. Longer ways go around by some ramp far off.
const MAX_ROUTE_POINTS = 16
const CAR_ROOM = Vector3.new(9, 5, 20)
const HEAD_HEIGHT = Vector3.yAxis * 1.5
const FOOT_AGENT = { AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 6 }
const ROUTE_SECONDS = 1
const CRUISE_SPEED, TURN_SPEED = 75, 26
-- How close a cruiser gets to someone on foot before its officers get out.
const ARRIVE_DISTANCE = 32
-- The farthest that officers go on foot.
const WALK_DISTANCE = 130
const SEARCH_RADIUS, SEARCH_SECONDS = 38, 5
const CHECK_SECONDS, NEW_PLACE_DISTANCE = 8, 5
const BLOCKED_CAR_SECONDS, BLOCKED_FOOT_SECONDS = 1.5, 0.6
const BACK_UP_SECONDS = 1.3

local Module = {}

local units = {} :: { Unit }
local startedAt = {} :: { [Player]: number }
local nextTipAt = {} :: { [Player]: number }
local nextUnitAt = {} :: { [Player]: number }
local pending = {} :: { [Player]: number }
local roads = {} :: { RoadGraph.Node }
local random = Random.new()

local function createRoute(): Route
	return { Points = {}, Jumps = {}, Index = 1, NextAt = 0 }
end

local function getGroundHeight(x: number, z: number): number?
	local params = RaycastParams.new()
	params.IgnoreWater = true
	params.RespectCanCollide = true
	local hit = workspace:Raycast(Vector3.new(x, 70, z), -Vector3.yAxis * 69, params)
	return hit and hit.Position.Y
end

-- What officers can look past.
local function createSightParams(): RaycastParams
	local ignored = CollectionService:GetTagged("Vehicle") :: { Instance }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	for _, unit in units do
		for _, officer in unit.Officers do
			table.insert(ignored, officer.Model)
		end
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

local function canSee(from: Vector3, to: Vector3, params: RaycastParams): boolean
	return (to - from).Magnitude <= PoliceCatalog.SightDistance
		and not workspace:Raycast(from, to - from, params)
end

-- A free place on a road near here to arrive from, out of sight when there is one.
local function findArrival(near: Vector3): CFrame?
	local range = PoliceCatalog.SpawnDistance
	local choices = {} :: { RoadGraph.Node }
	for _, node in roads do
		local distance = (node.Position - near).Magnitude
		if distance >= range.Min and distance <= range.Max then
			table.insert(choices, node)
		end
	end
	random:Shuffle(choices)
	local params = RaycastParams.new()
	params.IgnoreWater = true
	params.RespectCanCollide = true
	local overlap = OverlapParams.new()
	overlap.RespectCanCollide = true
	local fallback = nil :: CFrame?
	for index = 1, math.min(#choices, 30) do
		local node = choices[index]
		-- Already on its way, and from a road that leads there.
		local route = RoadGraph.findRoute(roads, node.Position, near)
		if not route or #route < 3 or #route > MAX_ROUTE_POINTS then
			continue
		end
		local place, look = route[1], (route[2] - route[1]) * FLAT
		local hit = workspace:Raycast(place + Vector3.yAxis * 6, -Vector3.yAxis * 12, params)
		if not hit or look.Magnitude < 1 then
			continue
		end
		local frame = CFrame.lookAlong(hit.Position, look.Unit)
		local room = frame + Vector3.yAxis * (1 + CAR_ROOM.Y / 2)
		if #workspace:GetPartBoundsInBox(room, CAR_ROOM, overlap) > 0 then
			continue
		end
		local eyes = hit.Position + Vector3.yAxis * 4
		if workspace:Raycast(eyes, near + HEAD_HEIGHT - eyes, params) then
			return frame
		end
		fallback = frame
	end
	return fallback
end

local function remove(unit: Unit)
	local index = table.find(units, unit)
	if index then
		table.remove(units, index)
	end
	for _, officer in unit.Officers do
		officer.Model:Destroy()
	end
	VehicleServerService:Remove(unit.Cruiser)
end

local function createUnitAsync(target: Player, frame: CFrame)
	-- First, because this part can fail, and then there is nothing to take back.
	local officers = {} :: { Officer }
	for index = 1, PoliceCatalog.OfficersPerUnit do
		local officer =
			PoliceBuilder.createOfficerAsync(frame + Vector3.yAxis * (6 + index * 6)) :: any
		officer.Route, officer.BlockedFor = createRoute(), 0
		table.insert(officers, officer)
	end
	local cruiser = PoliceBuilder.createCruiser(frame)
	if not cruiser then
		for _, officer in officers do
			officer.Model:Destroy()
		end
		return
	end
	local unit: Unit = {
		Target = target,
		Cruiser = cruiser,
		Chassis = cruiser:FindFirstChild(VehiclePhysics.ChassisName) :: BasePart,
		Officers = officers,
		Route = createRoute(),
		IsOnFoot = false,
		BlockedFor = 0,
		BackUpUntil = 0,
		HasBackedUp = false,
		CheckedPlace = Vector3.one * math.huge,
		SearchOffset = Vector3.zero,
		SearchUntil = 0,
	}
	for index, officer in officers do
		if index == 1 then
			VehicleServerService:SeatDriver(officer.Model, cruiser)
		else
			VehicleServerService:SeatPassenger(officer.Model, cruiser)
		end
		PoliceBuilder.animate(officer, "Sit")
	end
	-- They have to be in their seats before the car moves.
	task.wait(0.4)
	PoliceBuilder.setSiren(cruiser, true, true)
	table.insert(units, unit)
end

local function tip(player: Player, now: number)
	local character = player.Character
	if
		not character
		or WantedServerService:GetLevel(player) < PoliceCatalog.TipLevel
		or now < (nextTipAt[player] or 0)
	then
		return
	end
	nextTipAt[player] = now + PoliceCatalog.TipSeconds
	local position = character:GetPivot().Position
	local root = character.PrimaryPart
	if position.Y < PoliceCatalog.TipHeight and root then
		-- Ahead of someone who drives, so that cruisers don't only ever follow.
		local lead = root.AssemblyLinearVelocity * FLAT * PoliceCatalog.TipLeadSeconds
		WantedServerService:Tip(player, position + lead)
	end
end

local function sendUnits(now: number)
	local total = #units
	for _, count in pending do
		total += count
	end
	for _, player in WantedServerService:GetWanted() do
		local count = pending[player] or 0
		for _, unit in units do
			count += if unit.Target == player and not unit.LeavesAt then 1 else 0
		end
		local wanted = PoliceCatalog.UnitCounts[WantedServerService:GetLevel(player)]
		nextUnitAt[player] = nextUnitAt[player] or now + PoliceCatalog.ResponseSeconds
		startedAt[player] = startedAt[player] or now
		if count >= wanted or total >= PoliceCatalog.MaxUnits or now < nextUnitAt[player] then
			continue
		end
		nextUnitAt[player] = now + 1
		-- A fresh one, or the unit would start where the player was a while ago.
		nextTipAt[player] = nil
		tip(player, now)
		local arrival = findArrival(WantedServerService:GetLastSeen(player) :: Vector3)
		if arrival then
			total += 1
			pending[player] = (pending[player] or 0) + 1
			task.spawn(function()
				local isMade, problem = pcall(function(): string?
					createUnitAsync(player, arrival)
					return nil
				end)
				pending[player] -= 1
				if not isMade then
					-- The officers' clothes come from Roblox's servers, which can fail.
					warn(`[Police] A unit couldn't come: {problem}`)
				end
			end)
		end
	end
end

local function updateFootRoute(route: Route, from: Vector3, to: Vector3)
	local now = os.clock()
	if now < route.NextAt then
		return
	end
	route.NextAt = now + ROUTE_SECONDS * random:NextNumber(0.8, 1.2)
	task.spawn(function()
		local path = PathfindingService:CreatePath(FOOT_AGENT)
		-- Throws when the place is too far away. They keep to the old route then.
		local isFound = pcall(function()
			path:ComputeAsync(from, to)
		end)
		if not isFound or path.Status ~= Enum.PathStatus.Success then
			return
		end
		route.Points, route.Jumps, route.Index = {}, {}, 2
		for _, waypoint in path:GetWaypoints() do
			table.insert(route.Points, waypoint.Position)
			table.insert(route.Jumps, waypoint.Action == Enum.PathWaypointAction.Jump)
		end
	end)
end

-- The next point of the route that isn't reached or passed yet.
local function getNext(route: Route, from: Vector3, reach: number): Vector3?
	while route.Points[route.Index] do
		local point, after = route.Points[route.Index], route.Points[route.Index + 1]
		local isPassed = after
			and ((after - from) * FLAT).Magnitude < ((after - point) * FLAT).Magnitude
		if not isPassed and ((point - from) * FLAT).Magnitude >= reach then
			return point
		end
		route.Index += 1
	end
	return nil
end

local function getOut(unit: Unit)
	unit.IsOnFoot = true
	VehicleServerService:Drive(unit.Cruiser, nil)
	PoliceBuilder.setSiren(unit.Cruiser, true, false)
	for _, officer in unit.Officers do
		officer.Humanoid.Sit = false
	end
	task.delay(0.2, function()
		for _, officer in unit.Officers do
			if officer.Root:IsDescendantOf(workspace) and not officer.Humanoid.SeatPart then
				-- Otherwise the closest player's device would move them.
				officer.Root:SetNetworkOwner(nil)
			end
		end
	end)
end

local function getAngle(frame: CFrame, point: Vector3): number
	local place = frame:PointToObjectSpace(point)
	return math.atan2(place.X, -place.Z)
end

local function driveCar(unit: Unit, goal: Vector3, now: number)
	local chassis, route = unit.Chassis, unit.Route
	local place = chassis.Position
	local frame = VehiclePhysics.getLevelFrame(chassis)
	local speed = chassis.AssemblyLinearVelocity:Dot(frame.LookVector)
	if now < unit.BackUpUntil then
		VehicleServerService:Drive(unit.Cruiser, { Throttle = -1, Steer = 0.6, IsParking = false })
		return
	end
	local last = route.Points[#route.Points]
	if now >= route.NextAt then
		route.NextAt = now + ROUTE_SECONDS
		local node = RoadGraph.findNearest(roads, goal)
		-- The same way as before, unless the player has moved on.
		if not last or (node and (node.Position - last).Magnitude > 40) then
			route.Points = RoadGraph.findRoute(roads, place, goal) or {}
			route.Index = math.min(2, #route.Points)
		end
	end
	local point = getNext(route, place, 14 + math.abs(speed) * 0.15) or goal
	local angle = getAngle(frame, point)
	-- Slows down for the turn after this point too.
	local later = route.Points[route.Index + 2] or goal
	local turn = math.max(math.abs(angle), math.abs(getAngle(frame, later)) * 0.7)
	if math.abs(angle) > 2 then
		-- Backs around when the way leads behind it.
		VehicleServerService:Drive(
			unit.Cruiser,
			{ Throttle = -0.7, Steer = -math.sign(angle), IsParking = false }
		)
		return
	end
	local wanted = math.max(CRUISE_SPEED * (1 - turn / 1.4), TURN_SPEED)
	wanted = math.min(wanted, 12 + ((goal - place) * FLAT).Magnitude * 0.6)
	VehicleServerService:Drive(unit.Cruiser, {
		Throttle = math.clamp((wanted - speed) / 10, -1, 1),
		Steer = math.clamp(angle / 0.5, -1, 1),
		IsParking = false,
	})
end

local function walk(officer: Officer, goal: Vector3, isInSight: boolean)
	local humanoid, root = officer.Humanoid, officer.Root
	local offset = (goal - root.Position) * FLAT
	local pace = (root.AssemblyLinearVelocity * FLAT).Magnitude
	PoliceBuilder.animate(officer, if pace > 2 then "Run" else "Idle")
	if offset.Magnitude < 5 then
		humanoid:MoveTo(root.Position)
		return
	end
	officer.BlockedFor = if pace < 3 then officer.BlockedFor + TICK_SECONDS else 0
	if officer.BlockedFor > BLOCKED_FOOT_SECONDS then
		officer.BlockedFor = 0
		humanoid.Jump = true
	end
	if isInSight and math.abs(goal.Y - root.Position.Y) < 4 then
		humanoid:MoveTo(goal)
		return
	end
	updateFootRoute(officer.Route, root.Position, goal)
	local waypoint = getNext(officer.Route, root.Position, 3)
	if waypoint then
		humanoid:MoveTo(waypoint)
		if officer.Route.Jumps[officer.Route.Index] then
			humanoid.Jump = true
		end
	end
end

-- Gives up on this one, so that another can come from closer by.
local function replace(unit: Unit, now: number)
	remove(unit)
	nextUnitAt[unit.Target] = now + PoliceCatalog.ReplaceSeconds
end

local function getPlace(unit: Unit): Vector3
	return if unit.IsOnFoot then unit.Officers[1].Root.Position else unit.Chassis.Position
end

local function updateUnit(unit: Unit, now: number, params: RaycastParams)
	if unit.LeavesAt then
		if now >= unit.LeavesAt then
			remove(unit)
		end
		return
	end
	local lastSeen = WantedServerService:GetLastSeen(unit.Target)
	if not lastSeen then
		unit.LeavesAt = now + PoliceCatalog.LeaveSeconds
		VehicleServerService:Drive(unit.Cruiser, { Throttle = 0, Steer = 0, IsParking = true })
		PoliceBuilder.setSiren(unit.Cruiser, false, false)
		for _, officer in unit.Officers do
			if unit.IsOnFoot then
				officer.Humanoid:MoveTo(officer.Root.Position)
				PoliceBuilder.animate(officer, "Idle")
			end
		end
		return
	end
	local character = unit.Target.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local isDriven = seat ~= nil
		and seat.AssemblyLinearVelocity.Magnitude > PoliceCatalog.StoppedSpeed
	local distance = ((lastSeen - getPlace(unit)) * FLAT).Magnitude
	local farthest = if not unit.IsOnFoot
		then PoliceCatalog.LostDistance
		elseif isDriven then 60
		else WALK_DISTANCE * 1.5
	if distance > farthest then
		replace(unit, now)
		return
	end
	if not unit.IsOnFoot then
		driveCar(unit, lastSeen, now)
		local speed = unit.Chassis.AssemblyLinearVelocity.Magnitude
		unit.BlockedFor = if speed < 3 then unit.BlockedFor + TICK_SECONDS else 0
		local isBlocked = unit.BlockedFor > BLOCKED_CAR_SECONDS
		local hasArrived = distance < ARRIVE_DISTANCE or unit.Route.Index > #unit.Route.Points
		if isBlocked and not unit.HasBackedUp then
			unit.HasBackedUp = true
			unit.BlockedFor = 0
			unit.BackUpUntil = now + BACK_UP_SECONDS
		elseif (hasArrived and not isDriven) or (isBlocked and distance < WALK_DISTANCE) then
			getOut(unit)
		elseif isBlocked then
			replace(unit, now)
		end
		return
	end
	if (lastSeen - unit.CheckedPlace).Magnitude > NEW_PLACE_DISTANCE then
		-- They look exactly there first, and only then around it.
		unit.CheckedPlace = lastSeen
		unit.SearchOffset = Vector3.zero
		unit.SearchUntil = now + CHECK_SECONDS
	elseif now > unit.SearchUntil then
		local angle = random:NextNumber(0, 2 * math.pi)
		unit.SearchOffset = Vector3.new(math.cos(angle), 0, math.sin(angle))
			* random:NextNumber(10, SEARCH_RADIUS)
		unit.SearchUntil = now + SEARCH_SECONDS
	end
	local root = character and character:FindFirstChild("HumanoidRootPart")
	for _, officer in unit.Officers do
		local isInSight = root ~= nil
			and root:IsA("BasePart")
			and canSee(officer.Root.Position + HEAD_HEIGHT, root.Position, params)
		if isInSight then
			walk(officer, (root :: BasePart).Position, true)
		elseif ((lastSeen - officer.Root.Position) * FLAT).Magnitude > SEARCH_RADIUS + 10 then
			walk(officer, lastSeen, false)
		else
			walk(officer, lastSeen + unit.SearchOffset, false)
		end
	end
end

-- Whether the player is still at the scene, with no officers there yet.
local function isComing(player: Player, place: Vector3): boolean
	local lastSeen = WantedServerService:GetLastSeen(player)
	if
		not lastSeen
		or ((lastSeen - place) * FLAT).Magnitude > PoliceCatalog.SceneRadius
		or os.clock() - (startedAt[player] or os.clock()) > PoliceCatalog.MaxComingSeconds
	then
		return false
	end
	for _, unit in units do
		local distance = ((lastSeen - getPlace(unit)) * FLAT).Magnitude
		if unit.IsOnFoot and not unit.LeavesAt and distance < PoliceCatalog.SceneRadius then
			return false
		end
	end
	return true
end

local function watch(player: Player, params: RaycastParams)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		WantedServerService:Watch(player, nil, false)
		return
	end
	local seat = humanoid.SeatPart
	local reach = PoliceCatalog.HoldDistance
	if seat then
		local isStopped = seat.AssemblyLinearVelocity.Magnitude < PoliceCatalog.StoppedSpeed
		reach = if isStopped then PoliceCatalog.CarHoldDistance else 0
	end
	local isSeen, isHeld = false, false
	for _, unit in units do
		if unit.LeavesAt then
			continue
		end
		if not unit.IsOnFoot then
			local eyes = unit.Chassis.Position + Vector3.yAxis * 2
			isSeen = isSeen or canSee(eyes, root.Position, params)
			continue
		end
		for _, officer in unit.Officers do
			if canSee(officer.Root.Position + HEAD_HEIGHT, root.Position, params) then
				isSeen = true
				isHeld = isHeld or (officer.Root.Position - root.Position).Magnitude <= reach
			end
		end
	end
	WantedServerService:Watch(
		player,
		if isSeen then root.Position else nil,
		isHeld,
		isComing(player, root.Position)
	)
end

local function updateAsync()
	while true do
		task.wait(TICK_SECONDS)
		local wanted = WantedServerService:GetWanted()
		if #wanted == 0 and #units == 0 then
			continue
		end
		local now = os.clock()
		local params = createSightParams()
		for _, player in wanted do
			watch(player, params)
			tip(player, now)
		end
		for _, unit in table.clone(units) do
			updateUnit(unit, now, params)
		end
		sendUnits(now)
	end
end

-- The next alert starts with a fresh response.
function Module.forget(player: Player)
	nextUnitAt[player], startedAt[player] = nil, nil
end

function Module.start()
	roads = RoadGraph.build(MapData.Roads, getGroundHeight)
	task.spawn(updateAsync)
	Players.PlayerRemoving:Connect(function(player)
		nextUnitAt[player], startedAt[player], nextTipAt[player] = nil, nil, nil
	end)
end

return Module

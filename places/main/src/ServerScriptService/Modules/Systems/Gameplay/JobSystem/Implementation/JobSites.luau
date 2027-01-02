--!strict

--[[
	Finds the things in the city that jobs use, such as mailboxes, shelves, and stoves,
	and where someone can stand to use each one.
]]

const PathfindingService = game:GetService("PathfindingService")

const MapData = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/Implementation/MapData"
)

-- Indoor spots by what their building calls itself.
export type Site = { Name: string, Spots: { [string]: { PVInstance }? }, Position: Vector3 }

-- Boats aren't lent, so work stays on the land that roads reach.
const ROAD_LANDS = { [""] = true, ["Solmare Beach"] = true } :: { [string]: boolean? }
-- By model name. Uses are the buildings it counts in, and Street stands for outside any.
const STREET_KINDS = {
	Bench = { Kind = "Bench", Uses = { Street = true } },
	BoxSmall = { Kind = "Freight", Uses = { Warehouse = true } },
	BusStop = { Kind = "BusStop", Uses = { Street = true } },
	CargoCrate = { Kind = "Crate", Uses = { Street = true, PortTerminal = true } },
	DumpsterClosed = { Kind = "Dumpster", Uses = { Street = true } },
	Mailbox = { Kind = "Mailbox", Uses = { Street = true } },
	SemiTruck = { Kind = "Truck", Uses = { Street = true, PortTerminal = true } },
	ServiceKiosk = { Kind = "Service", Uses = { GasStation = true } },
} :: { [string]: { Kind: string, Uses: { [string]: boolean? } }? }
const STORE_SPOTS: { [string]: string? } = {
	CashRegister = "Counter",
	ClothesRack = "Shelf",
	["Metal Shelf"] = "Stock",
	ShopShelfA = "Shelf",
	ShopShelfB = "Shelf",
}
const RESTAURANT_SPOTS: { [string]: string? } = {
	CashRegister = "Counter",
	DinerBooth = "Table",
	IndustrialStove = "Stove",
	["Metal Shelf"] = "Stock",
}
const SITE_SPOTS = {
	Clothing = STORE_SPOTS,
	Convenience = STORE_SPOTS,
	Market = STORE_SPOTS,
	Restaurant = RESTAURANT_SPOTS,
} :: { [string]: { [string]: string? }? }

const BODY = Vector3.new(1.8, 3.6, 1.8)
-- From the floor to the middle of someone standing on it.
const STAND_HEIGHT = 3
const STAND_GAPS = { 1.8, 3 }
const MAX_STEP = 6
const ROOM_HEIGHT = 14
const PIER_LENGTH = 30
const PIER_INSET = 1.5
const CAST_DISTANCE = 7

local Module = {}

local spots = {} :: { [string]: { PVInstance }? }
local sites = {} :: { [string]: { Site }? }
-- Kept even when there is no position, so that no spot is searched twice.
local stands = {} :: { [PVInstance]: { Position: Vector3? }? }

local function isOnRoads(position: Vector3): boolean
	local nearest, nearestDistance = "", math.huge
	for index, line in MapData.Land do
		for point = 2, #line, 2 do
			const distance = math.abs(line[point] - position.X)
				+ math.abs(line[point + 1] - position.Z)
			if distance < nearestDistance then
				nearest, nearestDistance = MapData.LandNames[index], distance
			end
		end
	end
	return ROAD_LANDS[nearest] == true
end

local function getBuilding(item: Instance, root: Instance): Instance?
	local building = item.Parent
	while building and building ~= root and not building:GetAttribute("BuildingUse") do
		building = building.Parent
	end
	return if building ~= root then building else nil
end

local function addSpot(list: { [string]: { PVInstance }? }, kind: string, item: PVInstance)
	local group: { PVInstance } = list[kind] or {}
	list[kind] = group
	table.insert(group, item)
end

--[[
	Looks through the whole city once. Call it before anything else here.
]]
function Module.scan(root: Instance)
	table.clear(spots)
	table.clear(sites)
	table.clear(stands)
	local siteByBuilding = {} :: { [Instance]: Site? }
	for _, item in root:GetDescendants() do
		if item:IsA("BasePart") then
			const isLong = item.Name == "PierDeck"
				and math.max(item.Size.X, item.Size.Z) > PIER_LENGTH
			const kind = if item:GetAttribute("Interaction") == "HouseDoor"
				then "Door"
				elseif isLong then "Pier"
				else nil
			if kind and isOnRoads(item.Position) then
				addSpot(spots, kind, item)
			end
			continue
		end
		if not item:IsA("Model") then
			continue
		end
		const street = STREET_KINDS[item.Name]
		if not street and not STORE_SPOTS[item.Name] and not RESTAURANT_SPOTS[item.Name] then
			continue
		end
		const building = getBuilding(item, root)
		const use = if building then building:GetAttribute("BuildingUse") :: string else "Street"
		const position = item:GetPivot().Position
		if street and street.Uses[use] and isOnRoads(position) then
			addSpot(spots, street.Kind, item)
		end
		const kinds = SITE_SPOTS[use]
		const kind = kinds and kinds[item.Name]
		if building and kind and isOnRoads(position) then
			local site: Site = siteByBuilding[building]
				or { Name = building.Name, Spots = {}, Position = position }
			if not siteByBuilding[building] then
				siteByBuilding[building] = site
				const group = if use == "Restaurant" then "Restaurant" else "Store"
				local list: { Site } = sites[group] or {}
				sites[group] = list
				table.insert(list, site)
			end
			addSpot(site.Spots, kind, item)
		end
	end
end

--[[
	Drops the spots in shops and kitchens that nobody can walk to from the register,
	such as a shelf boxed in by others. Yields while paths are worked out.
]]
function Module.dropUnreachableAsync()
	for _, group in sites :: { [string]: { Site } } do
		for _, site in group do
			const counter = site.Spots.Counter and site.Spots.Counter[1]
			const from = counter and Module.getStand(counter)
			if not from then
				continue
			end
			for _, targets in site.Spots :: { [string]: { PVInstance } } do
				for _, target in targets do
					const to = Module.getStand(target)
					const path = PathfindingService:CreatePath({ AgentRadius = 1 })
					const isFound = to ~= nil
						and pcall(function()
							path:ComputeAsync(from, to)
						end)
					if target ~= counter and isFound and path.Status ~= Enum.PathStatus.Success then
						stands[target] = {}
					end
				end
			end
		end
	end
end

function Module.getSpots(kind: string): { PVInstance }
	return spots[kind] or {}
end

function Module.getSites(kind: "Restaurant" | "Store"): { Site }
	return sites[kind] or {}
end

local function createParams(target: Instance): RaycastParams
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { target }
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

-- Somewhere to stand at this offset from the target's middle, if there is floor and room.
local function tryStand(target: PVInstance, middle: Vector3, out: Vector3): Vector3?
	const params = createParams(target)
	-- Something in between, such as a wall, would put the player on its far side.
	if workspace:Raycast(middle, out, params) then
		return nil
	end
	const hit = workspace:Raycast(middle + out, Vector3.yAxis * -MAX_STEP, params)
	if not hit or hit.Normal.Y < 0.8 then
		return nil
	end
	const stand = hit.Position + Vector3.yAxis * STAND_HEIGHT
	const overlap = OverlapParams.new()
	overlap.RespectCanCollide = true
	const room = CFrame.new(hit.Position + Vector3.yAxis * (BODY.Y / 2 + 0.3))
	return if #workspace:GetPartBoundsInBox(room, BODY, overlap) == 0 then stand else nil
end

local function isIndoors(position: Vector3): boolean
	const above = workspace:Raycast(position, Vector3.yAxis * ROOM_HEIGHT)
	return above ~= nil and (above.Instance.Name == "Ceiling" or above.Instance.Name == "Wall")
end

local function findStandAround(target: PVInstance): Vector3?
	local frame, size
	if target:IsA("Model") then
		frame, size = target:GetBoundingBox()
	else
		frame, size = (target :: BasePart).CFrame, (target :: BasePart).Size
	end
	const middle = Vector3.new(
		frame.Position.X,
		math.min(frame.Position.Y, frame.Position.Y - size.Y / 2 + 3),
		frame.Position.Z
	)
	-- A caller waits outside. A door with rooms on both sides isn't a front door.
	const isDoor = target:GetAttribute("Interaction") == "HouseDoor"
	-- Trucks are loaded from behind.
	const front = if target.Name == "SemiTruck" then -1 else 1
	for _, gap in STAND_GAPS do
		for _, side in
			{
				frame.LookVector * front * (size.Z / 2 + gap),
				frame.LookVector * -front * (size.Z / 2 + gap),
				frame.RightVector * (size.X / 2 + gap),
				frame.RightVector * -(size.X / 2 + gap),
			}
		do
			const stand = tryStand(target, middle, side)
			if stand and not (isDoor and isIndoors(stand)) then
				return stand
			end
		end
	end
	return nil
end

-- The end of a pier with open water past it.
local function findPierEnd(deck: BasePart): Vector3?
	const size = deck.Size
	const along = if size.X > size.Z
		then deck.CFrame.RightVector * size.X / 2
		else deck.CFrame.LookVector * size.Z / 2
	for _, out in { along, -along } do
		const top = deck.Position + out - out.Unit * PIER_INSET + Vector3.yAxis * size.Y / 2
		const sea = workspace:Raycast(
			top + out.Unit * CAST_DISTANCE + Vector3.yAxis * 8,
			Vector3.yAxis * -40
		)
		const overlap = OverlapParams.new()
		overlap.RespectCanCollide = true
		const room = CFrame.new(top + Vector3.yAxis * (BODY.Y / 2 + 0.3))
		if
			sea
			and sea.Material == Enum.Material.Water
			and #workspace:GetPartBoundsInBox(room, BODY, overlap) == 0
		then
			return top + Vector3.yAxis * STAND_HEIGHT
		end
	end
	return nil
end

-- Where the middle of someone using this is, or nil when nobody can get to it.
function Module.getStand(target: PVInstance): Vector3?
	const known = stands[target]
	if known then
		return known.Position
	end
	const position = if target.Name == "PierDeck"
		then findPierEnd(target :: BasePart)
		else findStandAround(target)
	stands[target] = { Position = position }
	return position
end

return Module

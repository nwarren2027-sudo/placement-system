--!strict

-- Puts parcels along a street of the city, for anyone to bring back.

const CollectionService = game:GetService("CollectionService")

const JobProps =
	require("@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/Implementation/JobProps")
const MapData = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/Implementation/MapData"
)
const MapMath = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/MapMath"
)
const WorldEventCatalog = require("./WorldEventCatalog")

const CATALOG = WorldEventCatalog.LostParcels
const TRIES = 40
-- A street's sidewalk is within these heights. Roofs and awnings are above them.
const LOWEST, HIGHEST = 6, 13
-- No work starts on an island.
const AREAS = {
	"Financial District",
	"Commercial District",
	"Residential Suburbs",
	"Southside",
	"Marina District",
}

local Module = {}

local parcels = {} :: { [Model]: boolean? }
local random = Random.new()

local function findGround(x: number, z: number): Vector3?
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	local hit = workspace:Raycast(Vector3.new(x, 90, z), Vector3.yAxis * -120, params)
	local isSidewalk = hit
		and hit.Position.Y >= LOWEST
		and hit.Position.Y <= HIGHEST
		and hit.Normal.Y > 0.95
	return if hit and isSidewalk then hit.Position else nil
end

-- Places along a street, first on one side and then the other.
local function findSpots(line: { number }): { Vector3 }
	local spots = {}
	local side = 1
	for index = 2, #line - 3, 2 do
		local from = Vector2.new(line[index], line[index + 1])
		local to = Vector2.new(line[index + 2], line[index + 3])
		local along = (to - from).Unit
		local across = Vector2.new(-along.Y, along.X) * CATALOG.Sidewalk
		for distance = CATALOG.Gap, (to - from).Magnitude - CATALOG.Gap, CATALOG.Gap do
			local place = from + along * distance + across * side
			local ground = findGround(place.X, place.Y)
			if ground then
				table.insert(spots, ground)
				side = -side
			end
			if #spots == CATALOG.Count then
				return spots
			end
		end
	end
	return spots
end

local function add(ground: Vector3)
	local parcel = JobProps.create(
		CATALOG.Model,
		CFrame.new(ground) * CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
	)
	if not parcel then
		return
	end
	parcel:ScaleTo(CATALOG.Scale)
	local frame, size = parcel:GetBoundingBox()
	parcel:PivotTo(parcel:GetPivot() + Vector3.yAxis * (ground.Y + size.Y / 2 - frame.Position.Y))
	for _, part in parcel:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored, part.CanCollide = true, false
		end
	end
	local glow = Instance.new("Highlight")
	glow.FillTransparency = 1
	glow.OutlineColor = Color3.fromHex("39D6C7")
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = parcel
	parcel.Name = "LostParcel"
	parcel:SetAttribute("Interaction", "LostParcel")
	CollectionService:AddTag(parcel, "Interactable")
	parcels[parcel] = true
end

-- Returns the area and the middle of the street, or nil when no street had room.
function Module.begin(): (string?, Vector3?)
	for _ = 1, TRIES do
		local line = MapData.Roads[random:NextInteger(1, #MapData.Roads)]
		if line[1] ~= CATALOG.StreetWidth then
			continue
		end
		local area = MapMath.getAreaName(MapData, Vector2.new(line[2], line[3]))
		if not area or not table.find(AREAS, area) then
			continue
		end
		local spots = findSpots(line)
		if #spots >= CATALOG.MinCount then
			for _, spot in spots do
				add(spot)
			end
			if next(parcels) then
				return area, spots[math.ceil(#spots / 2)]
			end
		end
	end
	return nil, nil
end

-- Takes a parcel away. Returns how many are left, or nil when it was gone already.
function Module.take(parcel: Model): number?
	if not parcels[parcel] then
		return nil
	end
	parcels[parcel] = nil
	parcel:Destroy()
	local count = 0
	for _ in parcels do
		count += 1
	end
	return count
end

function Module.clear()
	for parcel in parcels do
		parcel:Destroy()
	end
	table.clear(parcels)
end

return Module

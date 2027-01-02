--!strict

-- The things a beach party needs, out of the city's own models. Players' screens add the
-- dancers and the fireworks.

const SoundService = game:GetService("SoundService")

const JobProps =
	require("@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/Implementation/JobProps")
const Pickups = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/Pickups"
)
const WorldEventCatalog = require("./WorldEventCatalog")

const CATALOG = WorldEventCatalog.BeachParty
const LIGHT_HEIGHT, LIGHT_RADIUS = 9, 13

local Module = {}

local things = {} :: { Instance }
local random = Random.new()

local function findGround(x: number, z: number): Vector3
	local from = CATALOG.Spot + Vector3.new(x, 0, z)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain :: Instance }
	local hit = workspace:Raycast(from, Vector3.yAxis * -100, params)
	return if hit then hit.Position else Vector3.new(from.X, 9, from.Z)
end

local function addMusic(ground: Vector3)
	local holder = Instance.new("Part")
	holder.Name = "PartyMusic"
	holder.Size = Vector3.one
	holder.Anchored, holder.Transparency = true, 1
	holder.CanCollide, holder.CanTouch, holder.CanQuery = false, false, false
	holder.Position = ground + Vector3.yAxis * 4
	for index, color in CATALOG.Lights do
		local angle = index / #CATALOG.Lights * math.pi * 2
		local attachment = Instance.new("Attachment")
		attachment.Position = Vector3.new(
			math.cos(angle) * LIGHT_RADIUS,
			LIGHT_HEIGHT - 4,
			math.sin(angle) * LIGHT_RADIUS
		)
		attachment.Parent = holder
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = color, 24, 1
		light.Parent = attachment
	end
	local music = Instance.new("Sound")
	music.SoundId = CATALOG.Music[random:NextInteger(1, #CATALOG.Music)]
	music.Volume = CATALOG.MusicVolume
	music.Looped = true
	music.RollOffMode = Enum.RollOffMode.InverseTapered
	music.RollOffMinDistance = 30
	music.RollOffMaxDistance = CATALOG.MusicDistance
	music.SoundGroup = SoundService:FindFirstChildOfClass("SoundGroup")
	music.Playing = true
	music.Parent = holder
	holder.Parent = workspace
	table.insert(things, holder)
end

-- Returns the middle of the party.
function Module.begin(): Vector3
	local middle = findGround(0, 0)
	for _, prop in CATALOG.Props do
		local ground = findGround(prop.X, prop.Z)
		local model = JobProps.create(
			prop.Name,
			CFrame.new(ground) * CFrame.Angles(0, math.rad(prop.Turn), 0)
		)
		if model then
			local frame, size = model:GetBoundingBox()
			local lift = ground.Y + size.Y / 2 - frame.Position.Y - 0.15
			model:PivotTo(model:GetPivot() + Vector3.yAxis * lift)
			table.insert(things, model)
		end
	end
	for _, snack in CATALOG.Snacks do
		local item = Pickups.spawn(snack.Item, 1, findGround(snack.X, snack.Z) + Vector3.yAxis * 6)
		if item then
			table.insert(things, item)
		end
	end
	addMusic(middle)
	return middle
end

function Module.clear()
	for _, thing in things do
		thing:Destroy()
	end
	table.clear(things)
end

return Module

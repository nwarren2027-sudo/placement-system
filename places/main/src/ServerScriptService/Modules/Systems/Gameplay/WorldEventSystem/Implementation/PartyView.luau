--!strict

-- The dancers and fireworks of a beach party, on this player's screen only.

const Debris = game:GetService("Debris")
const Lighting = game:GetService("Lighting")
const SoundService = game:GetService("SoundService")
const UserInputService = game:GetService("UserInputService")

const CityLifeCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/CityLifeSystem/Implementation/CityLifeCatalog"
)
const DayNightSharedService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/DayNightSystem/SystemPackage/DayNightSharedService"
)
const People = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/CityLifeSystem/Implementation/People"
)
const Scene = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/CityLifeSystem/Implementation/Scene"
)
const SettingsClientService = require(
	"@game/ServerScriptService/Modules/Systems/Core/SettingsSystem/SystemPackage/SettingsClientService"
)
const WorldEventCatalog = require("./WorldEventCatalog")

const CATALOG = WorldEventCatalog.BeachParty
const UPDATE_SECONDS = 0.5
const DANCE_RADIUS = NumberRange.new(8, 17)
const FIREWORK_SECONDS = NumberRange.new(3, 6)
const FIREWORK_HEIGHT = NumberRange.new(70, 110)
-- Out over the sea.
const FIREWORK_OFFSET, FIREWORK_SPREAD = Vector3.new(170, 0, 0), 90

local Module = {}

local dancers = {} :: { [number]: People.Person }
-- Goes up with every start and stop, so that an older loop can tell it is out of date.
local ticket = 0
local random = Random.new()

local function burst(middle: Vector3)
	local part = Instance.new("Part")
	part.Name = "Firework"
	part.Anchored, part.Transparency, part.Size = true, 1, Vector3.one
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	part.Position = middle
		+ FIREWORK_OFFSET
		+ Vector3.new(
			random:NextNumber(-20, 40),
			random:NextNumber(FIREWORK_HEIGHT.Min, FIREWORK_HEIGHT.Max),
			random:NextNumber(-FIREWORK_SPREAD, FIREWORK_SPREAD)
		)
	local color = Color3.fromHSV(random:NextNumber(), 0.65, 1)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission, emitter.LightInfluence = 1, 0
	emitter.Brightness = 1.3
	emitter.Size = NumberSequence.new(5, 1)
	emitter.Transparency = NumberSequence.new(0, 1)
	emitter.Lifetime = NumberRange.new(1.4, 2.2)
	emitter.Speed = NumberRange.new(62, 74)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 1.4
	emitter.Acceleration = Vector3.yAxis * -9
	emitter.Enabled = false
	emitter.Parent = part
	local sound = Instance.new("Sound")
	sound.SoundId = CATALOG.FireworkSound
	sound.Volume = 0.25
	sound.RollOffMinDistance, sound.RollOffMaxDistance = 120, CATALOG.FireworkDistance
	sound.SoundGroup = SoundService:FindFirstChildOfClass("SoundGroup")
	sound.Parent = part
	part.Parent = workspace
	emitter:Emit(130)
	sound:Play()
	Debris:AddItem(part, 7)
end

local function addDancers(middle: Vector3)
	local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local count = math.round(CATALOG.Dancers * (if isTouch then CityLifeCatalog.TouchShare else 1))
	for index = 1, count do
		if dancers[index] then
			continue
		end
		-- The same people in the same places for everyone.
		local own = Random.new(index)
		local looks = CATALOG.DancerLooks
		local person = People.create(looks[(index - 1) % #looks + 1], own)
		if not person then
			continue
		end
		local angle = index / CATALOG.Dancers * math.pi * 2
		local place = middle
			+ Vector3.new(math.cos(angle), 0, math.sin(angle))
				* own:NextNumber(DANCE_RADIUS.Min, DANCE_RADIUS.Max)
		local ground = Scene.findGround(place, middle.Y + 8, middle.Y - 12)
		local foot = if ground then ground.Position else place
		local lifted = foot + Vector3.yAxis * person.Height
		People.place(person, CFrame.lookAt(lifted, Vector3.new(middle.X, lifted.Y, middle.Z)))
		local track = People.animate(person, if index % 4 == 0 then "Cheer" else "Dance")
		track.TimePosition = own:NextNumber(0, 2)
		dancers[index] = person
	end
end

local function removeDancers()
	for _, person in dancers do
		People.remove(person)
	end
	table.clear(dancers)
end

function Module.start(middle: Vector3)
	ticket += 1
	local own = ticket
	local nextFirework = 0
	while ticket == own do
		local distance = (workspace.CurrentCamera.CFrame.Position - middle).Magnitude
		local hasPeople = SettingsClientService:Get("CityLife") == "On"
		if distance < CATALOG.ViewDistance and hasPeople then
			addDancers(middle)
		elseif next(dancers) then
			removeDancers()
		end
		local now = os.clock()
		if
			distance < CATALOG.FireworkDistance
			and now >= nextFirework
			and DayNightSharedService:IsNight(Lighting.ClockTime)
		then
			nextFirework = now + random:NextNumber(FIREWORK_SECONDS.Min, FIREWORK_SECONDS.Max)
			burst(middle)
		end
		task.wait(UPDATE_SECONDS)
	end
end

function Module.stop()
	ticket += 1
	removeDancers()
end

return Module

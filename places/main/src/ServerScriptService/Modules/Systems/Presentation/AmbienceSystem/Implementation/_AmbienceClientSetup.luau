--!strict

-- Chooses what this player hears of the city, from where they are, the hour, and the weather.

const Lighting = game:GetService("Lighting")
const SoundService = game:GetService("SoundService")

const AmbienceCatalog = require("./AmbienceCatalog")
const AmbienceClientService = require("../SystemPackage/AmbienceClientService")
const DayNightSharedService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/DayNightSystem/SystemPackage/DayNightSharedService"
)
const MapData = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/Implementation/MapData"
)
const MapMath = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/MapMath"
)
const RainView = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/WeatherSystem/Implementation/RainView"
)
const SettingsClientService = require(
	"@game/ServerScriptService/Modules/Systems/Core/SettingsSystem/SystemPackage/SettingsClientService"
)
const WeatherCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/WeatherSystem/Implementation/WeatherCatalog"
)

const UPDATE_SECONDS = 1

local Module = {}

local function choose(): AmbienceClientService.Sounds
	local eye = workspace.CurrentCamera.CFrame.Position
	local name = MapMath.getAreaName(MapData, Vector2.new(eye.X, eye.Z))
	local area = name and AmbienceCatalog.Areas[name] or AmbienceCatalog.Areas.Elsewhere
	local isNight = DayNightSharedService:IsNight(Lighting.ClockTime)
	local isCovered = RainView.isCovered()
	local share = math.clamp(1 - eye.Y / AmbienceCatalog.SilentHeight, 0, 1)
	-- In steps, or a slow climb would start a new fade every second.
	share = math.ceil(share * 5) / 5 * (if isCovered then AmbienceCatalog.IndoorShare else 1)
	local weather = WeatherCatalog[workspace:GetAttribute("Weather") :: string]
	local rain = if weather then weather.Rain else 0
	local sounds = {} :: AmbienceClientService.Sounds
	local beds: { string } = if isNight then area.Night else area.Day
	for _, bed in beds do
		-- Birds and crickets hide from the rain, and it drowns the rest.
		sounds[AmbienceCatalog.Beds[bed].Id] = AmbienceCatalog.Beds[bed].Volume
			* share
			* (1 - rain * 0.7)
	end
	if rain > 0 then
		sounds[AmbienceCatalog.Beds.Rain.Id] = AmbienceCatalog.Beds.Rain.Volume * share * rain
	end
	return sounds
end

local function addThunder(group: SoundGroup)
	local claps = {} :: { Sound }
	for _, id in AmbienceCatalog.Thunder do
		local clap = Instance.new("Sound")
		clap.SoundId = id
		clap.SoundGroup = group
		clap.Parent = SoundService
		table.insert(claps, clap)
	end
	local random = Random.new()
	workspace:GetAttributeChangedSignal("LightningAt"):Connect(function()
		local wait = AmbienceCatalog.ThunderDelay
		task.wait(random:NextNumber(wait.Min, wait.Max))
		local clap = claps[random:NextInteger(1, #claps)]
		clap.Volume = AmbienceCatalog.ThunderVolume
			* (if RainView.isCovered() then AmbienceCatalog.IndoorShare else 1)
		clap.PlaybackSpeed = random:NextNumber(0.85, 1.05)
		clap:Play()
	end)
end

function Module:Start()
	task.spawn(function()
		local group = SoundService:WaitForChild(AmbienceCatalog.GroupName) :: SoundGroup
		SettingsClientService:ObserveChanged(function()
			local option = SettingsClientService:Get("CitySounds")
			group.Volume = AmbienceCatalog.GroupVolumes[option] or 1
		end)
		addThunder(group)
		while true do
			AmbienceClientService:Play(choose(), group)
			task.wait(UPDATE_SECONDS)
		end
	end)
end

return Module

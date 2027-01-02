--!strict

-- Shows the city's weather on this player's screen, a little at a time as it changes.

const GuiService = game:GetService("GuiService")
const Lighting = game:GetService("Lighting")
const RunService = game:GetService("RunService")
const TweenService = game:GetService("TweenService")

const DayNightClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/DayNightSystem/SystemPackage/DayNightClientService"
)
const RainView = require("./RainView")
const WeatherCatalog = require("./WeatherCatalog")

const CHANGE_SECONDS, UPDATE_SECONDS = 25, 0.5
-- Far enough apart for eyes that flashes bother.
const LIGHTNING_SECONDS = NumberRange.new(9, 22)
const FLASH_SECONDS, FLASH_BRIGHTNESS = 0.45, 0.22

local Module = {}

local random = Random.new()

local function flash()
	if GuiService.ReducedMotionEnabled then
		return
	end
	local effect = Instance.new("ColorCorrectionEffect")
	effect.Brightness = FLASH_BRIGHTNESS
	effect.Parent = Lighting
	local tween = TweenService:Create(effect, TweenInfo.new(FLASH_SECONDS), { Brightness = 0 })
	tween.Completed:Once(function()
		effect:Destroy()
	end)
	tween:Play()
end

local function getLook(): WeatherCatalog.Look
	local weather = workspace:GetAttribute("Weather")
	return WeatherCatalog[if typeof(weather) == "string" then weather else "Clear"]
end

local function showAsync()
	local shown = table.clone(getLook().Sky) :: { [string]: number }
	local rain = getLook().Rain
	local from, fromRain, look, changedAt = shown, rain, getLook(), -math.huge
	local nextFlash = 0
	while true do
		local now = os.clock()
		if getLook() ~= look then
			from, fromRain, look, changedAt = table.clone(shown), rain, getLook(), now
			nextFlash = now + CHANGE_SECONDS / 2
		end
		local alpha = math.min((now - changedAt) / CHANGE_SECONDS, 1)
		for name, value in look.Sky :: any do
			shown[name] = math.lerp(from[name], value, alpha)
		end
		rain = math.lerp(fromRain, look.Rain, alpha)
		DayNightClientService:SetWeather(shown :: any)
		-- A few lonely drops look like a mistake.
		RainView.setStrength(if rain > 0.1 then rain else 0)
		if look.HasLightning and now >= nextFlash then
			nextFlash = now + random:NextNumber(LIGHTNING_SECONDS.Min, LIGHTNING_SECONDS.Max)
			flash()
			workspace:SetAttribute("LightningAt", now)
		end
		task.wait(UPDATE_SECONDS)
	end
end

function Module:Start()
	task.spawn(showAsync)
	RunService.Heartbeat:Connect(RainView.step)
end

return Module

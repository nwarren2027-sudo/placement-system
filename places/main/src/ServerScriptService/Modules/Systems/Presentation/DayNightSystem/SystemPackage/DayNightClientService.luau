--!strict

--[[
	Shows the time of day on this player's screen: sun, sky color, street lamps, and
	lit windows. The map marks what changes at night with the tags below.
]]

const CollectionService = game:GetService("CollectionService")
const Lighting = game:GetService("Lighting")

const DayNightSharedService = require("./DayNightSharedService")

type Look = {
	Clock: number,
	Ambient: Color3,
	Outdoor: Color3,
	Brightness: number,
	Exposure: number,
	Air: Color3,
	Decay: Color3,
	Haze: number,
	Clouds: Color3,
}
type DayState = { Material: Enum.Material, Color: Color3, Surface: SurfaceAppearance? }

local rgb = Color3.fromRGB

const UPDATE_INTERVAL = 0.5
const CHANGES_PER_FRAME = 300
-- Lights and window grids that turn on.
const LIGHT_TAG = "NightLight"
-- Bulbs that glow, in their own color.
const GLOW_TAG = "NightGlow"
-- Panes that glow in the color of their NightColor attribute.
const WINDOW_TAG = "NightWindow"

const NIGHT: Look = {
	Clock = 0,
	Ambient = rgb(66, 72, 104),
	Outdoor = rgb(92, 102, 142),
	Brightness = 1.2,
	Exposure = 0.35,
	Air = rgb(64, 78, 118),
	Decay = rgb(24, 28, 50),
	Haze = 1,
	Clouds = rgb(62, 68, 96),
}
const DAY: Look = {
	Clock = 0,
	Ambient = rgb(92, 94, 100),
	Outdoor = rgb(134, 140, 150),
	Brightness = 2.6,
	Exposure = 0,
	Air = rgb(199, 216, 232),
	Decay = rgb(106, 140, 170),
	Haze = 1.9,
	Clouds = rgb(255, 255, 255),
}
const DAWN: Look = {
	Clock = 0,
	Ambient = rgb(92, 84, 96),
	Outdoor = rgb(136, 118, 122),
	Brightness = 1.7,
	Exposure = 0.05,
	Air = rgb(240, 198, 172),
	Decay = rgb(126, 92, 102),
	Haze = 2,
	Clouds = rgb(255, 214, 190),
}
const DUSK: Look = {
	Clock = 0,
	Ambient = rgb(88, 74, 90),
	Outdoor = rgb(128, 102, 116),
	Brightness = 1.8,
	Exposure = 0.05,
	Air = rgb(255, 160, 140),
	Decay = rgb(152, 78, 118),
	Haze = 2.2,
	Clouds = rgb(255, 166, 158),
}

local function at(look: Look, clock: number): Look
	local copy = table.clone(look)
	copy.Clock = clock
	return copy
end

const LOOKS = {
	at(NIGHT, 0),
	at(NIGHT, 5),
	at(DAWN, 6.4),
	at(DAY, 8.2),
	at(DAY, 16.6),
	at(DUSK, 18.2),
	at(NIGHT, 19.8),
	at(NIGHT, 24),
}

local isNight: boolean? = nil
local offset = 0
local dayStates: { [BasePart]: DayState? } = {}

local Module = setmetatable({}, DayNightSharedService)

local function getLook(clockTime: number): Look
	for index = 2, #LOOKS do
		local from, to = LOOKS[index - 1], LOOKS[index]
		if clockTime <= to.Clock then
			local alpha = (clockTime - from.Clock) / (to.Clock - from.Clock)
			return {
				Clock = clockTime,
				Ambient = from.Ambient:Lerp(to.Ambient, alpha),
				Outdoor = from.Outdoor:Lerp(to.Outdoor, alpha),
				Brightness = math.lerp(from.Brightness, to.Brightness, alpha),
				Exposure = math.lerp(from.Exposure, to.Exposure, alpha),
				Air = from.Air:Lerp(to.Air, alpha),
				Decay = from.Decay:Lerp(to.Decay, alpha),
				Haze = math.lerp(from.Haze, to.Haze, alpha),
				Clouds = from.Clouds:Lerp(to.Clouds, alpha),
			}
		end
	end
	return LOOKS[#LOOKS]
end

local function switchLight(light: Instance, isOn: boolean)
	(light :: any).Enabled = isOn
end

local function switchGlow(bulb: Instance, isOn: boolean)
	(bulb :: BasePart).Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
end

local function switchWindow(instance: Instance, isOn: boolean)
	local pane = instance :: BasePart
	local state = dayStates[pane]
	if isOn and not state then
		local surface = pane:FindFirstChildOfClass("SurfaceAppearance")
		dayStates[pane] = { Material = pane.Material, Color = pane.Color, Surface = surface }
		if surface then
			-- A surface texture hides the glow.
			surface.Parent = nil
		end
		pane.Material = Enum.Material.Neon
		local color = pane:GetAttribute("NightColor")
		if typeof(color) == "Color3" then
			pane.Color = color
		end
	elseif state and not isOn then
		dayStates[pane] = nil
		pane.Material = state.Material
		pane.Color = state.Color
		if state.Surface then
			state.Surface.Parent = pane
		end
	end
end

const SWITCHES = {
	[LIGHT_TAG] = switchLight,
	[GLOW_TAG] = switchGlow,
	[WINDOW_TAG] = switchWindow,
}

local function switchAllAsync(isOn: boolean)
	local changes = 0
	for tag, switch in SWITCHES do
		for _, instance in CollectionService:GetTagged(tag) do
			-- A later switch replaces this one.
			if isNight ~= isOn then
				return
			end
			switch(instance, isOn)
			changes += 1
			if changes % CHANGES_PER_FRAME == 0 then
				task.wait()
			end
		end
	end
end

--[[
	Makes this screen look like an hour of the day, from 0 up to 24.
]]
function Module:ShowTime(clockTime: number)
	local look = getLook(clockTime)
	Lighting.ClockTime = clockTime
	Lighting.Ambient = look.Ambient
	Lighting.OutdoorAmbient = look.Outdoor
	Lighting.Brightness = look.Brightness
	Lighting.ExposureCompensation = look.Exposure
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		atmosphere.Color = look.Air
		atmosphere.Decay = look.Decay
		atmosphere.Haze = look.Haze
	end
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		clouds.Color = look.Clouds
	end
	local isDark = DayNightSharedService:IsNight(clockTime)
	if isDark ~= isNight then
		isNight = isDark
		task.spawn(switchAllAsync, isDark)
	end
end

--[[
	Moves the clock ahead on this screen only. The shared time does not change.
]]
function Module:SkipAhead(hours: number)
	offset += hours
end

function Module:Start()
	for tag, switch in SWITCHES do
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(instance)
			switch(instance, isNight == true)
		end)
		-- Streaming can take a lit window away, and its day look has to go with it.
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
			switch(instance, false)
		end)
	end
	task.spawn(function()
		while true do
			local startedAt = workspace:GetAttribute(DayNightSharedService.StartAttribute)
			if typeof(startedAt) == "number" then
				local now = workspace:GetServerTimeNow()
				local clockTime = DayNightSharedService:GetClockTime(now, startedAt)
				Module:ShowTime((clockTime + offset) % 24)
			end
			task.wait(UPDATE_INTERVAL)
		end
	end)
end

return Module

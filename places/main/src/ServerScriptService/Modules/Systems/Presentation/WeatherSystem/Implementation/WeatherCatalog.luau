--!strict

const DayNightClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/DayNightSystem/SystemPackage/DayNightClientService"
)

export type Look = {
	Name: string,
	Icon: string,
	Sky: DayNightClientService.Weather,
	-- From 0 to 1.
	Rain: number,
	HasLightning: boolean?,
}

return {
	Clear = {
		Name = "Clear",
		Icon = "☀",
		Sky = {
			Light = 1,
			Gray = 0,
			Haze = 0,
			Density = 0,
			Cover = 0.56,
			CloudDensity = 0.45,
			Fog = 0,
		},
		Rain = 0,
	},
	Cloudy = {
		Name = "Cloudy",
		Icon = "☁",
		Sky = {
			Light = 0.7,
			Gray = 0.4,
			Haze = 0.4,
			Density = 0.02,
			Cover = 0.84,
			CloudDensity = 0.7,
			Fog = 0,
		},
		Rain = 0,
	},
	Mist = {
		Name = "Sea mist",
		Icon = "🌫",
		Sky = {
			Light = 0.7,
			Gray = 0.55,
			Haze = 1.6,
			Density = 0.16,
			Cover = 0.95,
			CloudDensity = 0.5,
			Fog = 1,
		},
		Rain = 0,
	},
	Rain = {
		Name = "Rain",
		Icon = "🌧",
		Sky = {
			Light = 0.5,
			Gray = 0.65,
			Haze = 0.9,
			Density = 0.06,
			Cover = 0.95,
			CloudDensity = 0.85,
			Fog = 0.9,
		},
		Rain = 0.6,
	},
	Storm = {
		Name = "Thunderstorm",
		Icon = "⛈",
		Sky = {
			Light = 0.35,
			Gray = 0.75,
			Haze = 1.2,
			Density = 0.09,
			Cover = 1,
			CloudDensity = 1,
			Fog = 0.92,
		},
		Rain = 1,
		HasLightning = true,
	},
} :: { [string]: Look }

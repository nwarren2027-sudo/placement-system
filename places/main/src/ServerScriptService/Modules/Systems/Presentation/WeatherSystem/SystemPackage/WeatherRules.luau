--!strict

-- Which weather follows which, and for how long it stays.

export type Weather = "Clear" | "Cloudy" | "Mist" | "Rain" | "Storm"
type Step = { Seconds: NumberRange, Next: { { Weather: Weather, Chance: number } } }

const Module = {}

-- Rain always comes out of a cloudy sky, and a storm out of rain. Chances add up to 1.
Module.Steps = {
	Clear = {
		Seconds = NumberRange.new(360, 600),
		Next = { { Weather = "Cloudy", Chance = 0.75 }, { Weather = "Mist", Chance = 0.25 } },
	},
	Cloudy = {
		Seconds = NumberRange.new(120, 240),
		Next = { { Weather = "Clear", Chance = 0.5 }, { Weather = "Rain", Chance = 0.5 } },
	},
	Mist = {
		Seconds = NumberRange.new(150, 240),
		Next = { { Weather = "Clear", Chance = 1 } },
	},
	Rain = {
		Seconds = NumberRange.new(150, 270),
		Next = { { Weather = "Cloudy", Chance = 0.6 }, { Weather = "Storm", Chance = 0.4 } },
	},
	Storm = {
		Seconds = NumberRange.new(120, 200),
		Next = { { Weather = "Rain", Chance = 0.5 }, { Weather = "Cloudy", Chance = 0.5 } },
	},
} :: { [Weather]: Step }

-- The weather after this one, for a roll from 0 to 1.
function Module.getNext(weather: Weather, roll: number): Weather
	const choices = Module.Steps[weather].Next
	for _, choice in choices do
		if roll < choice.Chance then
			return choice.Weather
		end
		roll -= choice.Chance
	end
	return choices[#choices].Weather
end

return Module

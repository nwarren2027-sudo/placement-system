--!strict

export type Setting = { Name: string, Label: string, Options: { string } }

-- In the order the settings screen lists them. The first option is the default. Saves hold
-- the Name and the option, so renaming either sets players back to the default.
return {
	{ Name = "Minimap", Label = "Minimap", Options = { "On", "Off" } },
	{ Name = "MapTurns", Label = "Minimap turns with you", Options = { "On", "Off" } },
	{
		Name = "HudSize",
		Label = "Button and minimap size",
		Options = { "Normal", "Large", "Small" },
	},
	{ Name = "Fights", Label = "Fights with players", Options = { "On", "Off" } },
	{ Name = "CityLife", Label = "People and traffic", Options = { "On", "Off" } },
	{ Name = "CitySounds", Label = "City sounds", Options = { "On", "Quiet", "Off" } },
	{ Name = "MessageTime", Label = "Messages stay for", Options = { "6 seconds", "12 seconds" } },
} :: { Setting }

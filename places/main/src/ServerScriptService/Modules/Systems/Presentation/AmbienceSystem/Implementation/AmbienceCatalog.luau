--!strict

-- What each part of the city sounds like. Every sound is from the free Pro Sound Effects
-- library on Roblox.

type Bed = { Id: string, Volume: number }
type Area = { Day: { string }, Night: { string } }

local Module = {}

-- Everything the city plays is in this group, so that one setting reaches all of it.
Module.GroupName = "CitySounds"
Module.GroupVolumes = { On = 1, Quiet = 0.4, Off = 0 } :: { [string]: number? }

Module.Beds = {
	Traffic = { Id = "rbxassetid://9112888010", Volume = 0.22 },
	NightTraffic = { Id = "rbxassetid://9112819963", Volume = 0.2 },
	Birds = { Id = "rbxassetid://9112831284", Volume = 0.16 },
	Crickets = { Id = "rbxassetid://9112764040", Volume = 0.2 },
	Harbor = { Id = "rbxassetid://9112868965", Volume = 0.28 },
	Marina = { Id = "rbxassetid://9112829678", Volume = 0.28 },
	Surf = { Id = "rbxassetid://9126201834", Volume = 0.2 },
	Rain = { Id = "rbxassetid://9112854469", Volume = 0.45 },
} :: { [string]: Bed }
Module.Thunder = { "rbxassetid://9120016021", "rbxassetid://9120016256" }
Module.ThunderVolume = 0.5
-- The sound follows the light.
Module.ThunderDelay = NumberRange.new(0.8, 3)

-- By the names the map shows. Elsewhere is for the islands and the sea.
Module.Areas = {
	["Financial District"] = { Day = { "Traffic" }, Night = { "NightTraffic" } },
	["Commercial District"] = { Day = { "Traffic" }, Night = { "NightTraffic" } },
	["Residential Suburbs"] = { Day = { "Birds" }, Night = { "Crickets" } },
	Southside = { Day = { "Traffic", "Birds" }, Night = { "Crickets" } },
	["Industrial District & Port"] = { Day = { "Harbor" }, Night = { "Harbor" } },
	["Marina District"] = { Day = { "Marina" }, Night = { "Marina" } },
	["Solmare Beach"] = { Day = { "Surf" }, Night = { "Surf", "NightTraffic" } },
	Elsewhere = { Day = { "Surf" }, Night = { "Surf" } },
} :: { [string]: Area }

-- The city gets quiet on the way up, and under a roof.
Module.SilentHeight = 700
Module.IndoorShare = 0.35

return Module

--!strict

local Module = {}

-- What a till holds, by the kind of business. A run of work pays about $1,700.
Module.Rewards = {
	["Convenience store"] = 1800,
	["Clothing store"] = 2400,
	["Grocery store"] = 2200,
	Restaurant = 1800,
} :: { [string]: number? }
-- For shops that nobody can buy.
Module.Reward = 2000
-- On an island, where most hiding places are across the water.
Module.Unreachable = { Tavern = true } :: { [string]: boolean? }
Module.Store = { RoundCount = 4, FirstLength = 3, Seconds = 50, MinCrew = 1, MaxCrew = 1 }
-- Places that take a crew, by the name of the building. Each player gets the reward.
Module.CrewPlaces = { ["Aurelia Jewelers"] = 5000, ["Pearl & Stone"] = 5000 } :: {
	[string]: number?,
}
Module.Crew = { RoundCount = 5, FirstLength = 4, Seconds = 80, MinCrew = 2, MaxCrew = 4 }
-- From the free Pro Sound Effects library on Roblox.
Module.AlarmSound = "rbxassetid://9113087540"
Module.AlarmSeconds = 25

return Module

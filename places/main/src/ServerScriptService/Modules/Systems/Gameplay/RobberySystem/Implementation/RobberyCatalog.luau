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
Module.RoundCount = 4
Module.Seconds = 50
-- From the free Pro Sound Effects library on Roblox.
Module.AlarmSound = "rbxassetid://9113087540"
Module.AlarmSeconds = 25

return Module

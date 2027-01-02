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
Module.Store = {
	RoundCount = 4,
	FirstLength = 3,
	Seconds = 50,
	MinCrew = 1,
	MaxCrew = 1,
	Cooldown = 15 * 60,
}
-- Places that take a crew, by the name of the building. Each player gets the reward.
Module.CrewPlaces = { ["Aurelia Jewelers"] = 5000, ["Pearl & Stone"] = 5000 } :: {
	[string]: number?,
}
Module.Crew = {
	RoundCount = 5,
	FirstLength = 4,
	Seconds = 80,
	MinCrew = 2,
	MaxCrew = 4,
	Cooldown = 15 * 60,
}

local function createBank(
	difficulty: string,
	reward: number,
	patterns: { Count: number, FirstLength: number, Seconds: number },
	vault: { SwitchSeconds: number, GrabSeconds: number, LootCount: number }
)
	return {
		Difficulty = difficulty,
		Reward = reward,
		RoundCount = patterns.Count,
		FirstLength = patterns.FirstLength,
		Seconds = patterns.Seconds,
		MinCrew = 2,
		MaxCrew = 4,
		Cooldown = 30 * 60,
		Vault = {
			SwitchSeconds = vault.SwitchSeconds,
			GrabSeconds = vault.GrabSeconds,
			LootCount = vault.LootCount,
			-- Reaches every corner of the lobby from the vault door.
			Radius = 80,
		},
	}
end

-- By the name of the building. Each player gets the reward.
Module.Banks = {
	["First Bay Bank"] = createBank(
		"Easy",
		8000,
		{ Count = 4, FirstLength = 4, Seconds = 75 },
		{ SwitchSeconds = 45, GrabSeconds = 50, LootCount = 8 }
	),
	["Harbor Trust Bank"] = createBank(
		"Medium",
		11000,
		{ Count = 5, FirstLength = 4, Seconds = 85 },
		{ SwitchSeconds = 40, GrabSeconds = 45, LootCount = 10 }
	),
	["Solmare National Bank"] = createBank(
		"Hard",
		15000,
		{ Count = 5, FirstLength = 5, Seconds = 90 },
		{ SwitchSeconds = 35, GrabSeconds = 40, LootCount = 12 }
	),
}
-- From the free Pro Sound Effects library on Roblox.
Module.AlarmSound = "rbxassetid://9113087540"
Module.AlarmSeconds = 25

return Module

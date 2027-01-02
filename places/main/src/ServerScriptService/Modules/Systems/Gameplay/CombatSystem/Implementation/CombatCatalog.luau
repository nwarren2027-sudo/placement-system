--!strict

const CombatTypes = require("../SystemPackage/CombatTypes")

type SafePlace = { Position: Vector2, Radius: number }

local Module = {}

Module.Fists = {
	Damage = 10,
	Seconds = 0.5,
	Windup = 0.14,
	Reach = 6.5,
	Arc = 110,
	Style = "Punch",
	Sound = "Swing",
} :: CombatTypes.Attack
-- By item. Reach costs strength: fists, the skillet, and the slugger all do about 20 a
-- second, and the blasters about half that.
Module.Attacks = {
	Skillet = {
		Damage = 14,
		Seconds = 0.7,
		Windup = 0.18,
		Reach = 7,
		Arc = 100,
		Style = "Swing",
		Sound = "Swing",
	},
	Slugger = {
		Damage = 18,
		Seconds = 0.9,
		Windup = 0.22,
		Reach = 8,
		Arc = 110,
		Style = "Swing",
		Sound = "Swing",
	},
	StarMallet = {
		Damage = 32,
		Seconds = 1.8,
		Windup = 0.45,
		Reach = 8.5,
		Arc = 90,
		Style = "Swing",
		Sound = "Swing",
	},
	PaintBlaster = {
		Damage = 12,
		Seconds = 1,
		Windup = 0.1,
		Reach = 30,
		Arc = 30,
		Style = "Shoot",
		Sound = "Paint",
		Beam = Color3.fromRGB(255, 92, 190),
	},
	RetroZapper = {
		Damage = 12,
		Seconds = 1.3,
		Windup = 0.1,
		Reach = 60,
		Arc = 16,
		Style = "Shoot",
		Sound = "Zap",
		Beam = Color3.fromRGB(90, 220, 255),
	},
} :: { [string]: CombatTypes.Attack? }
-- How much damage each vest takes in one fight.
Module.Armor = { FloatVest = 25, GuardVest = 50 } :: { [string]: number? }
-- Roblox's own sounds.
Module.Sounds = {
	Swing = "rbxassetid://12222200",
	Hit = "rbxassetid://12222046",
	Zap = "rbxassetid://22919513",
	Paint = "rbxassetid://27127089",
}
-- Seen from above.
Module.SafePlaces = {
	-- Where players arrive.
	{ Position = Vector2.new(-1080, -1233), Radius = 140 },
	-- Solmare Bay Medical Center.
	{ Position = Vector2.new(-1400, -1775), Radius = 120 },
	-- Police headquarters.
	{ Position = Vector2.new(-1490, -1548), Radius = 110 },
	-- Lakeside School.
	{ Position = Vector2.new(-2581, -1539), Radius = 130 },
	-- The prison.
	{ Position = Vector2.new(2900, -3565), Radius = 350 },
} :: { SafePlace }
-- Homes are rooms high above the city, and nobody can be hurt in one.
Module.HomeHeight = 4000
-- People to practice on, in front of the Courtside Boxing Gym.
Module.Partners = {
	{ Name = "Practice Partner", Position = Vector3.new(-3436, 10, 590), Look = 1 },
	{ Name = "Practice Partner", Position = Vector3.new(-3450, 10, 590), Look = 3 },
}

function Module.isSafe(position: Vector3): boolean
	if position.Y > Module.HomeHeight then
		return true
	end
	local flat = Vector2.new(position.X, position.Z)
	for _, place in Module.SafePlaces do
		if (flat - place.Position).Magnitude <= place.Radius then
			return true
		end
	end
	return false
end

return Module

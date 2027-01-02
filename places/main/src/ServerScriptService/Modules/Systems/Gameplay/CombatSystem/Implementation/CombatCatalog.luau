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
} :: CombatTypes.Attack
-- Roblox's own sounds.
Module.Sounds = { Swing = "rbxassetid://12222200", Hit = "rbxassetid://12222046" }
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

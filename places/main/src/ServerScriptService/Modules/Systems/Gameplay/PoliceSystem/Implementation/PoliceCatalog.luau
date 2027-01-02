--!strict

local Module = {}

-- The alert that each offense starts, from 1 to 3.
Module.Levels = {
	Store = 1,
	Crew = 2,
	Bank = 3,
	Deal = 1,
	Attack = 1,
}
-- Dealing with at least this much heat brings the police.
Module.DealHeat = 80
-- Someone who hits back within this many seconds is only defending themselves.
Module.DefenseSeconds = 30
-- What turning yourself in costs at each alert, as far as the player has the money. Being
-- caught means prison instead.
Module.Fines = { 100, 300, 750 }

-- How many cruisers come for one player at each alert, and for everyone together.
Module.UnitCounts = { 1, 2, 3 }
Module.MaxUnits = 6
Module.OfficersPerUnit = 2
Module.SpawnDistance = NumberRange.new(130, 270)
-- The first ones need a moment to arrive, and so do those that take over from a lost one.
Module.ResponseSeconds = 4
Module.ReplaceSeconds = 4
-- Units this far from where the player was last seen give way to closer ones.
Module.LostDistance = 340
Module.LeaveSeconds = 6
-- Hiding counts once the player is this far from where they were last seen, once officers are
-- there, or once this long has passed, for places that no road leads to.
Module.SceneRadius, Module.MaxComingSeconds = 80, 40

-- From this alert on, people in the city call in where the player is, this often. Homes are
-- above this height, and nobody can look into those.
Module.TipLevel, Module.TipSeconds, Module.TipHeight = 2, 9, 4000
Module.TipLeadSeconds = 7

-- Slower than a player who sprints, and faster than one who walks.
Module.OfficerSpeed = 21
Module.SightDistance = 110
Module.HoldDistance = 7
-- From a stopped car's middle.
Module.CarHoldDistance = 14
Module.StoppedSpeed = 6

-- Police headquarters. Both look at the street.
Module.DeskOfficer = CFrame.new(-1452, 14.9, -1536.5) * CFrame.Angles(0, math.pi, 0)
Module.ParkedCruiser = CFrame.new(-1552, 10, -1488) * CFrame.Angles(0, math.pi, 0)

-- From VehicleCatalog.
Module.Cruiser = "Pickup"
-- Pro Sound Effects.
Module.SirenSound = "rbxassetid://9125709614"
-- Roblox's own.
Module.Animations = {
	Idle = "rbxassetid://507766388",
	Run = "rbxassetid://507767714",
	Sit = "rbxassetid://2506281703",
}

return Module

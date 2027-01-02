--!strict

--[[
	How a gang earns reputation, and what its level is worth. Each activity counts only so
	often a day. Honest work and working side by side can earn the most, and anything aimed
	at other gangs runs out soon, so there is nothing to gain from going after one all day.
]]

const GangRules = require("./GangRules")

type Gang = GangRules.Gang
export type Activity = "Job" | "Together" | "Heist" | "Rent" | "Capture" | "Guard" | "Crate"
export type Counts = { [string]: number }
export type Entry = {
	Id: Activity,
	Icon: string,
	Text: string,
	Reputation: number,
	-- How many a day earn reputation.
	Daily: number,
}
export type Achievement = {
	Name: string,
	Activity: Activity,
	Goal: number,
	Reputation: number,
}

local Module = {}

-- The ids are saved with gangs. Never rename or reuse one.
Module.Activities = {
	{ Id = "Job", Icon = "💼", Text = "Finish a job", Reputation = 5, Daily = 100 },
	{
		Id = "Together",
		Icon = "🤝",
		Text = "Work while another member works",
		Reputation = 5,
		Daily = 100,
	},
	{ Id = "Heist", Icon = "💰", Text = "Get away with a robbery", Reputation = 10, Daily = 20 },
	{ Id = "Rent", Icon = "🏠", Text = "Get paid by a neighborhood", Reputation = 5, Daily = 24 },
	{ Id = "Capture", Icon = "🚩", Text = "Take a neighborhood", Reputation = 30, Daily = 4 },
	{
		Id = "Guard",
		Icon = "🛡️",
		Text = "Keep a crate in a raid",
		Reputation = 10,
		Daily = 10,
	},
	{ Id = "Crate", Icon = "📦", Text = "Bring home a raid crate", Reputation = 10, Daily = 10 },
} :: { Entry }

-- None for stolen crates, on purpose.
Module.Achievements = {
	{ Name = "First shift", Activity = "Job", Goal = 10, Reputation = 50 },
	{ Name = "Better together", Activity = "Together", Goal = 25, Reputation = 100 },
	{ Name = "On the map", Activity = "Capture", Goal = 1, Reputation = 50 },
	{ Name = "Clean getaway", Activity = "Heist", Goal = 5, Reputation = 75 },
	{ Name = "Safe house", Activity = "Guard", Goal = 10, Reputation = 150 },
	{ Name = "Hard workers", Activity = "Job", Goal = 100, Reputation = 150 },
	{ Name = "Landlords", Activity = "Rent", Goal = 50, Reputation = 200 },
	{ Name = "Inseparable", Activity = "Together", Goal = 250, Reputation = 500 },
	{ Name = "Masterminds", Activity = "Heist", Goal = 50, Reputation = 400 },
	{ Name = "City workers", Activity = "Job", Goal = 1000, Reputation = 1000 },
} :: { Achievement }

-- The reputation that each level starts at.
Module.Levels = { 0, 100, 300, 700, 1500, 3000, 6000, 10000, 16000, 25000 }
const RENT_PER_LEVEL = 0.05
const DAY_SECONDS = 86400

function Module.getReputation(gang: Gang): number
	return gang.Progress and gang.Progress.Reputation or 0
end

function Module.getLevel(gang: Gang): number
	local reputation, level = Module.getReputation(gang), 1
	for index, start in Module.Levels do
		level = if reputation >= start then index else level
	end
	return level
end

-- How much more than the usual rent this level gets, as a share of it.
function Module.getRentBonus(level: number): number
	return (level - 1) * RENT_PER_LEVEL
end

-- How often they have ever done it.
function Module.getTotal(gang: Gang, activity: Activity): number
	return gang.Progress and gang.Progress.Totals[activity] or 0
end

-- How often it earned reputation today.
function Module.getToday(gang: Gang, activity: Activity, now: number): number
	local progress = gang.Progress
	return if progress and progress.Day == now // DAY_SECONDS
		then progress.Today[activity] or 0
		else 0
end

function Module.hasAchievement(gang: Gang, achievement: Achievement): boolean
	return Module.getTotal(gang, achievement.Activity) >= achievement.Goal
end

-- Adds what the gang did. Everything counts for the totals, whatever the day's limits.
function Module.add(gang: Gang, counts: Counts, now: number): (Gang?, string?)
	if gang.IsGone then
		return nil, "That gang is gone."
	end
	local new = GangRules.copy(gang)
	local reputation = Module.getReputation(gang)
	local today, totals = {} :: Counts, {} :: Counts
	for _, entry in Module.Activities do
		local count = counts[entry.Id] or 0
		local before = Module.getToday(gang, entry.Id, now)
		local counted = math.clamp(entry.Daily - before, 0, count)
		reputation += counted * entry.Reputation
		today[entry.Id] = before + counted
		totals[entry.Id] = Module.getTotal(gang, entry.Id) + count
	end
	local progress = {
		Reputation = reputation,
		Totals = totals,
		Day = now // DAY_SECONDS,
		Today = today,
	}
	new.Progress = progress
	for _, achievement in Module.Achievements do
		if
			Module.hasAchievement(new, achievement) and not Module.hasAchievement(gang, achievement)
		then
			reputation += achievement.Reputation
		end
	end
	progress.Reputation = reputation
	return new, nil
end

return Module

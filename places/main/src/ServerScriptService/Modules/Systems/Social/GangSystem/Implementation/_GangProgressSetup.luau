--!strict

const Players = game:GetService("Players")

const GangCatalog = require("./GangCatalog")
const GangProgress = require("../SystemPackage/GangProgress")
const GangProgressServerService = require("../SystemPackage/GangProgressServerService")
const GangRules = require("../SystemPackage/GangRules")
const GangServerService = require("../SystemPackage/GangServerService")
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const JobCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/Implementation/JobCatalog"
)
const JobServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/SystemPackage/JobServerService"
)
const RaidServerService = require(
	"@game/ServerScriptService/Modules/Systems/Social/RaidSystem/SystemPackage/RaidServerService"
)
const RobberyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/RobberySystem/SystemPackage/RobberyServerService"
)
const TerritoryServerService = require(
	"@game/ServerScriptService/Modules/Systems/Social/TerritorySystem/SystemPackage/TerritoryServerService"
)

local Module = {}

local function onSaved(old: GangRules.Gang, new: GangRules.Gang)
	local messages = {}
	for _, achievement in GangProgress.Achievements do
		if
			GangProgress.hasAchievement(new, achievement)
			and not GangProgress.hasAchievement(old, achievement)
		then
			table.insert(
				messages,
				`🏅 Gang achievement: {achievement.Name}! +{achievement.Reputation} reputation`
			)
		end
	end
	local level = GangProgress.getLevel(new)
	if level > GangProgress.getLevel(old) then
		table.insert(
			messages,
			`⭐ {new.Name} is level {level} now! {GangCatalog.describeLevel(level)}`
		)
	end
	for _, player in Players:GetPlayers() do
		if GangServerService:GetGang(player) == new then
			for _, message in messages do
				InteractionServerService:Notify(player, message)
			end
		end
	end
end

function Module:Init()
	GangProgressServerService:Configure({
		GetGang = function(player)
			return GangServerService:GetGang(player)
		end,
		ChangeAsync = function(gangId, change)
			return GangServerService:ChangeAsync(gangId, change)
		end,
		OnSaved = onSaved,
	})
	JobServerService:ObserveFinished(function(player, jobId)
		-- Hiding loot and prison duty run like jobs, but aren't any.
		local job = JobCatalog.Jobs[jobId]
		if job and not job.IsSecret then
			GangProgressServerService:AddWork(player, "Job")
		end
	end)
	RobberyServerService:ObserveStage(function(players, _, stage)
		if stage == "Escaped" then
			for _, player in players do
				GangProgressServerService:AddWork(player, "Heist")
			end
		end
	end)
	TerritoryServerService:ObserveEarned(function(gangId, event, count)
		GangProgressServerService:Add(
			gangId,
			if event == "Captured" then "Capture" else "Rent",
			count
		)
	end)
	RaidServerService:ObserveFinished(function(raid, taken, kept)
		GangProgressServerService:Add(raid.Attacker.Id, "Crate", taken)
		GangProgressServerService:Add(raid.Defender.Id, "Guard", kept)
	end)
end

return Module

--!strict

const Players = game:GetService("Players")

const BeachParty = require("./BeachParty")
const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const DayNightSharedService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/DayNightSystem/SystemPackage/DayNightSharedService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const JobCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/Implementation/JobCatalog"
)
const JobServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/SystemPackage/JobServerService"
)
const LostParcels = require("./LostParcels")
const OpeningHours = require(
	"@game/ServerScriptService/Modules/Systems/Economy/OpeningHoursSystem/SystemPackage/OpeningHours"
)
const WorldEventCatalog = require("./WorldEventCatalog")
const WorldEventServerService = require("../SystemPackage/WorldEventServerService")
const addDevCommand = require("@game/ServerScriptService/Modules/Utilities/addDevCommand")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

local Module = {}

local random = Random.new()

local function beginParcels(): WorldEventServerService.Details?
	local area, position = LostParcels.begin()
	if not area or not position then
		return nil
	end
	local reward = formatMoney(WorldEventCatalog.LostParcels.Reward)
	return {
		Title = "Lost parcels",
		Icon = "📦",
		Text = `A van lost its load in {area}. {reward} for each box you find.`,
		Seconds = WorldEventCatalog.LostParcels.Seconds,
		Place = "Lost parcels",
		Position = position,
	}
end

local function beginBusyJob(): WorldEventServerService.Details?
	local jobs = {}
	for _, entry in JobCatalog.getSorted() do
		-- Jobs that pay by the order have no pay of their own to add to.
		if entry.Job.Pay > 0 then
			table.insert(jobs, entry)
		end
	end
	local chosen = jobs[random:NextInteger(1, #jobs)]
	local bonus = WorldEventCatalog.BusyJob.Bonus
	JobServerService:SetBonus(chosen.Id, bonus)
	return {
		Title = "Help wanted",
		Icon = chosen.Job.Icon,
		Text = `{chosen.Job.Name} work pays {bonus * 100}% extra right now.`,
		Seconds = WorldEventCatalog.BusyJob.Seconds,
	}
end

local function beginParty(): WorldEventServerService.Details?
	if
		not OpeningHours.isOpen(WorldEventCatalog.BeachParty.Hours, DayNightSharedService:GetNow())
	then
		return nil
	end
	return {
		Title = "Beach party",
		Icon = "🎉",
		Text = "Music, fireworks, and free snacks at Solmare Beach.",
		Seconds = WorldEventCatalog.BeachParty.Seconds,
		Place = "Beach party",
		Position = BeachParty.begin(),
	}
end

local function pickUp(player: Player, target: PVInstance): string?
	local reward = WorldEventCatalog.LostParcels.Reward
	local left = LostParcels.take(target :: Model)
	if not left then
		return nil
	end
	if not CurrencyServerService:Grant(player, reward, "Lost parcel") then
		return "The reward couldn't be added. Your cash may be full."
	end
	DataServerService:SaveSoon(player)
	if left == 0 then
		WorldEventServerService:Finish("📦 Every lost parcel was found. Thank you!")
		return `📦 You earned {formatMoney(reward)}.`
	end
	return `📦 You earned {formatMoney(reward)}. {left} left to find.`
end

function Module:Init()
	WorldEventServerService:Configure({
		Events = {
			LostParcels = { Begin = beginParcels, End = LostParcels.clear },
			BusyJob = {
				Begin = beginBusyJob,
				End = function()
					JobServerService:SetBonus(nil, 0)
				end,
			},
			BeachParty = { Begin = beginParty, End = BeachParty.clear },
		},
		Announce = function(message)
			for _, player in Players:GetPlayers() do
				InteractionServerService:Notify(player, message)
			end
		end,
	})
	InteractionServerService:Register("LostParcel", {
		ActionText = "Pick up",
		ObjectText = "Lost parcel",
		MaxDistance = 9,
		Use = pickUp,
	})
	-- "/event BeachParty" in the chat, in Studio, and "/event" to end it.
	addDevCommand("/event", function(_, words)
		WorldEventServerService:Finish("The event was stopped.")
		WorldEventServerService:Begin(words[2] or "")
	end)
end

return Module

--!strict

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")

const CombatServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/CombatSystem/SystemPackage/CombatServerService"
)
const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
)
const CustodyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PrisonSystem/SystemPackage/CustodyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const JobServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/SystemPackage/JobServerService"
)
const MarketServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/MarketSystem/SystemPackage/MarketServerService"
)
const PoliceBuilder = require("./PoliceBuilder")
const PoliceCatalog = require("./PoliceCatalog")
const PoliceUnits = require("./PoliceUnits")
const PrisonCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PrisonSystem/Implementation/PrisonCatalog"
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
const WantedServerService = require("../SystemPackage/WantedServerService")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

type Fight = { StartedBy: Player, LastHitAt: number }

local Module = {}

-- By the two players' user ids, the lower one first.
local fights = {} :: { [string]: Fight? }

local function reportAt(player: Player, level: number, reason: string, position: Vector3?)
	local character = player.Character
	local place = position or (character and character:GetPivot().Position)
	if place then
		WantedServerService:Report(player, level, reason, place)
	end
end

-- Takes as much of a fine as the player can pay, and returns how much that was.
local function charge(player: Player, fine: number): number
	local data = DataServerService:GetData(player)
	if not data then
		return 0
	end
	local amount = math.min(fine, math.max(data.Currency.Cash, data.Currency.Bank))
	if amount < 1 then
		return 0
	end
	local isPaid = CurrencyServerService:Purchase(player, amount, "Police fine", function()
		return true
	end)
	return if isPaid then amount else 0
end

local function loseLoot(player: Player)
	local shift = JobServerService:GetShift(player)
	if shift and shift.JobId == "Getaway" then
		JobServerService:Quit(player)
	end
end

local function onCaught(player: Player, level: number)
	loseLoot(player)
	CustodyServerService:Arrest(player, PrisonCatalog.SentenceSeconds[level])
end

local function onHit(hit: CombatServerService.Hit)
	local attacker, victim = hit.Attacker, hit.Victim
	local key =
		`{math.min(attacker.UserId, victim.UserId)}/{math.max(attacker.UserId, victim.UserId)}`
	local now = os.clock()
	local last = fights[key]
	local isNew = not last or now - last.LastHitAt > PoliceCatalog.DefenseSeconds
	local startedBy = if last and not isNew then last.StartedBy else attacker
	fights[key] = { StartedBy = startedBy, LastHitAt = now }
	if not hit.IsKnockout then
		return
	end
	fights[key] = nil
	local flag = TerritoryServerService:GetContested(victim)
	local isFairGame = WantedServerService:GetLevel(victim) > 0
		or RobberyServerService:IsRobbing(victim)
		-- Both gangs chose to fight over the flag.
		or RaidServerService:AreOpponents(attacker, victim)
		or flag ~= nil and TerritoryServerService:GetContested(attacker) == flag
	if startedBy == attacker and not isFairGame then
		reportAt(
			attacker,
			PoliceCatalog.Levels.Attack,
			"You started a fight and knocked someone out."
		)
	end
end

local function surrender(player: Player): string
	local level = WantedServerService:GetLevel(player)
	if level == 0 then
		return "👮 You're not wanted for anything. Have a good day."
	end
	WantedServerService:Clear(player)
	loseLoot(player)
	local paid = charge(player, PoliceCatalog.Fines[level])
	return `👮 Thanks for coming in. You paid {formatMoney(paid)}, and you don't have to go to prison.`
end

-- Behind the front desk, and a cruiser outside the vehicle bay.
local function staffStationAsync()
	PoliceBuilder.createCruiser(PoliceCatalog.ParkedCruiser)
	local officer = PoliceBuilder.createOfficerAsync(PoliceCatalog.DeskOfficer)
	officer.Root.Anchored = true
	PoliceBuilder.animate(officer, "Idle")
	officer.Model:SetAttribute("Interaction", "PoliceDesk")
	CollectionService:AddTag(officer.Model, "Interactable")
end

function Module:Init()
	WantedServerService:Configure({
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		OnCaught = onCaught,
		OnChanged = function(player, view)
			local clockOffset = workspace:GetServerTimeNow() - os.clock()
			player:SetAttribute("WantedLevel", if view then view.Level else 0)
			player:SetAttribute("WantedSeen", view ~= nil and view.IsSeen)
			player:SetAttribute("WantedHeld", view ~= nil and view.IsHeld)
			player:SetAttribute("WantedComing", view ~= nil and view.IsComing)
			-- In whole tenths, so that it stays the same while nothing changes.
			local dropsAt = if view then math.round((view.DropsAt + clockOffset) * 10) / 10 else 0
			player:SetAttribute("WantedDropsAt", dropsAt)
			if not view then
				PoliceUnits.forget(player)
			end
		end,
	})
	RobberyServerService:ObserveStage(function(crew, place, stage)
		if stage ~= "Fled" then
			return
		end
		local level = if place.Vault
			then PoliceCatalog.Levels.Bank
			elseif place.MinCrew > 1 then PoliceCatalog.Levels.Crew
			else PoliceCatalog.Levels.Store
		for _, player in crew do
			reportAt(player, level, "The police are coming for you.", place.Position)
		end
	end)
	MarketServerService:ObserveOffense(function(player, offense)
		if offense == "Trap" then
			reportAt(player, PoliceCatalog.Levels.Deal, "That buyer worked with the police.")
		elseif
			offense == "Sale"
			and MarketServerService:GetHeat(player) >= PoliceCatalog.DealHeat
			and WantedServerService:GetLevel(player) == 0
		then
			reportAt(player, PoliceCatalog.Levels.Deal, "You dealt with too much heat on you.")
		end
	end)
	CombatServerService:ObserveHit(onHit)
	InteractionServerService:Register("PoliceDesk", {
		ActionText = "Turn yourself in",
		ObjectText = "Front desk officer",
		MaxDistance = 10,
		Use = surrender,
	})
	Players.PlayerRemoving:Connect(function(player)
		for key, fight in fights :: { [string]: Fight } do
			if (fight :: any).StartedBy == player then
				fights[key] = nil
			end
		end
	end)
end

function Module:Start()
	PoliceUnits.start()
	task.spawn(staffStationAsync)
end

return Module

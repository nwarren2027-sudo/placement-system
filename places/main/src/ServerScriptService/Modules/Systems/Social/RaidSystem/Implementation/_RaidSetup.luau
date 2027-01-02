--!strict

const Players = game:GetService("Players")
const ReplicatedStorage = game:GetService("ReplicatedStorage")

const CombatServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/CombatSystem/SystemPackage/CombatServerService"
)
const GangCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Social/GangSystem/Implementation/GangCatalog"
)
const GangRules =
	require("@game/ServerScriptService/Modules/Systems/Social/GangSystem/SystemPackage/GangRules")
const GangServerService = require(
	"@game/ServerScriptService/Modules/Systems/Social/GangSystem/SystemPackage/GangServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const JobProps =
	require("@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/Implementation/JobProps")
const JobServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/SystemPackage/JobServerService"
)
const RaidCrates = require("./RaidCrates")
const RaidRules = require("../SystemPackage/RaidRules")
const RaidServerService = require("../SystemPackage/RaidServerService")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")
const TerritoryCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Social/TerritorySystem/Implementation/TerritoryCatalog"
)

-- From the middle of the building's front wall, along it. The door and the garage are right
-- of these.
const FIRST_X, CRATE_GAP, FRONT_GAP = -24, 4.5, 4
-- The farthest flag is 340 studs from its headquarters.
const MAX_DISTANCE, MAX_HEIGHT = 600, 60
const CARRY_ATTRIBUTE = "RaidCrate"

type Raid = RaidServerService.Raid
type Scene = { Front: CFrame, HomeName: string, Flag: Vector3, FlagName: string }

local Module = {}

local scenes = {} :: { [string]: Scene }
local entry = Instance.new("Configuration")
local revision = 0

local function getScene(raid: Raid): Scene
	return scenes[raid.Defender.Headquarters :: string]
end

local function getCrateSpot(scene: Scene, index: number): Vector3
	return (scene.Front * CFrame.new(FIRST_X + (index - 1) * CRATE_GAP, 5, 0)).Position
end

local function findScenes()
	local flags = {} :: { [string]: Vector2 }
	for _, territory in TerritoryCatalog.Territories do
		flags[territory.Name] = territory.Flag
	end
	local headquarters = {} :: { [string]: GangCatalog.Headquarters }
	for _, place in GangCatalog.Headquarters do
		headquarters[place.Name] = place
	end
	for _, building in workspace:GetDescendants() do
		local place = headquarters[building.Name]
		local frame, size = building:GetAttribute("RoomFrame"), building:GetAttribute("RoomSize")
		if place and typeof(frame) == "CFrame" and typeof(size) == "Vector3" then
			local flag = flags[place.Area]
			scenes[place.Id] = {
				Front = frame * CFrame.new(0, 0, -size.Z / 2 - FRONT_GAP),
				HomeName = place.Name,
				Flag = Vector3.new(flag.X, frame.Y, flag.Y),
				FlagName = `{place.Area} flag`,
			}
		end
	end
end

-- What everyone's screen may show of the raid.
local function show(raid: Raid?)
	if raid then
		local scene = getScene(raid)
		local taken = 0
		for _, crate in raid.Crates do
			taken += if crate.State == "Taken" then 1 else 0
		end
		local values: { [string]: any } = {
			Phase = raid.Phase,
			AttackerId = raid.Attacker.Id,
			AttackerName = raid.Attacker.Name,
			DefenderId = raid.Defender.Id,
			DefenderName = raid.Defender.Name,
			EndsAt = workspace:GetServerTimeNow() + raid.EndsAt - os.clock(),
			Taken = taken,
			CrateValue = raid.CrateValue,
			Home = getCrateSpot(scene, 3),
			HomeName = scene.HomeName,
			Flag = scene.Flag,
			FlagName = scene.FlagName,
		}
		for name, value in values do
			entry:SetAttribute(name, value)
		end
	else
		entry:SetAttribute("Phase", nil)
		for index = 1, RaidRules.Crates do
			RaidCrates.remove(index)
		end
	end
	revision += 1
	entry:SetAttribute("Revision", revision)
end

local function showCrate(
	index: number,
	crate: RaidServerService.Crate,
	raid: Raid,
	oldCarrier: Player?
)
	local scene = getScene(raid)
	local oldCharacter = oldCarrier and oldCarrier.Character
	if oldCarrier and oldCharacter then
		oldCarrier:SetAttribute(CARRY_ATTRIBUTE, nil)
		JobProps.stopCarrying(oldCharacter)
	end
	if crate.State == "Home" then
		RaidCrates.place(index, getCrateSpot(scene, index), scene.Front)
	elseif crate.State == "Dropped" and oldCharacter then
		RaidCrates.place(index, oldCharacter:GetPivot().Position, oldCharacter:GetPivot())
	else
		RaidCrates.remove(index)
	end
	local carrier = crate.Carrier
	if carrier and carrier.Character then
		carrier:SetAttribute(CARRY_ATTRIBUTE, true)
		JobProps.carry(carrier.Character, "Crate")
	end
end

local function beginAsync(attackerId: string, defenderId: string): string?
	local seconds = RaidRules.WarningSeconds + RaidRules.RaidSeconds
	local raided, problem = GangServerService:ChangeAsync(defenderId, function(gang)
		return GangRules.beRaided(gang, os.time(), seconds, RaidRules.SafeSeconds)
	end)
	if not raided then
		return problem
	end
	local _, attackProblem = GangServerService:ChangeAsync(attackerId, function(gang)
		return GangRules.startRaid(gang, os.time(), RaidRules.RestSeconds)
	end)
	return attackProblem
end

-- shortcut: a crash between the two saves loses at most one raid's money; the other order
-- could make money from nothing.
local function takeAsync(fromId: string, toId: string, amount: number): number
	local taken = 0
	local changed = GangServerService:ChangeAsync(fromId, function(gang)
		taken = math.min(gang.Funds, amount)
		return GangRules.takeFunds(gang, amount)
	end)
	if not changed then
		return 0
	end
	GangServerService:AddFundsAsync(toId, taken)
	return taken
end

function Module:Init()
	entry.Name = "Raid"
	entry.Parent = ReplicatedStorage
	findScenes()
	RaidServerService:Configure({
		GetPlayers = function()
			return Players:GetPlayers()
		end,
		GetGang = function(player)
			return GangServerService:GetGang(player)
		end,
		GetHeadquartersName = function(id)
			local place = GangCatalog.getHeadquarters(id)
			return if place then place.Name else id
		end,
		BeginAsync = beginAsync,
		TakeAsync = takeAsync,
		GetAbsence = function(player)
			return CombatServerService:GetAbsence(player)
		end,
		GetBurden = function(player)
			return if JobServerService:GetShift(player)
				then "Finish or quit your job first."
				else nil
		end,
		IsAtFlag = function(player, raid)
			return Reach.isNear(player, getScene(raid).Flag, TerritoryCatalog.Radius)
		end,
		IsInReach = function(player, raid)
			local character = player.Character
			local offset = character
				and character:GetPivot().Position - getScene(raid).Front.Position
			return offset ~= nil
				and math.abs(offset.Y) < MAX_HEIGHT
				and offset.Magnitude < MAX_DISTANCE
		end,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		OnCrateChanged = showCrate,
		OnChanged = show,
	})
	CombatServerService:ObserveHit(function(hit)
		RaidServerService:OnHit(hit.Victim)
	end)
	InteractionServerService:Register("RaidCrate", {
		ActionText = "Take",
		ObjectText = "Crate",
		MaxDistance = 8,
		Use = function(player, target)
			return RaidServerService:UseCrate(player, target:GetAttribute("CrateIndex") :: number)
		end,
	})
end

return Module

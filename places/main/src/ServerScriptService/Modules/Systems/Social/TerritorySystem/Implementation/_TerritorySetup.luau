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
const GangStore =
	require("@game/ServerScriptService/Modules/Systems/Social/GangSystem/SystemPackage/GangStore")
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")
const TerritoryCatalog = require("./TerritoryCatalog")
const TerritoryFlag = require("./TerritoryFlag")
const TerritoryRules = require("../SystemPackage/TerritoryRules")
const TerritoryServerService = require("../SystemPackage/TerritoryServerService")

-- Above or below the flag's foot, so that nobody takes part from a roof.
const MAX_HEIGHT = 12
const FREE_COLOR = Color3.fromRGB(190, 198, 204)
-- On a player at a flag: why they don't count there.
const NOTE_ATTRIBUTE = "TerritoryNote"
const NOTES = {
	Locked = "It was just taken. Wait until it opens again.",
	Full = `Your gang holds {TerritoryRules.MaxHeld} already, and that's the most.`,
}

local Module = {}

local flags = {} :: { [string]: TerritoryFlag.Flag }
local entries = {} :: { [string]: Configuration }
local names = {} :: { [string]: string }
-- When someone who was knocked out counts again, in os.clock() time.
local returnsAt = {} :: { [Player]: number? }

local function isAtFlag(player: Player, id: string): boolean
	local position = Reach.getPosition(player)
	local offset = position and position - flags[id].Position
	return offset ~= nil
		and math.abs(offset.Y) <= MAX_HEIGHT
		and Vector2.new(offset.X, offset.Z).Magnitude <= TerritoryCatalog.Radius
end

-- Why a player at a flag can't take part, or nil when they can.
local function getNote(player: Player, id: string): string?
	local gang = GangServerService:GetGang(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local left = (returnsAt[player] or 0) - os.clock()
	if not gang then
		return "Only gangs can take it. Open Gang on your phone."
	elseif humanoid and humanoid.SeatPart then
		return "Get out of the vehicle to take part."
	elseif left > 0 then
		return `You were knocked out. You count again in {math.ceil(left)} s.`
	elseif not CombatServerService:CanBeHurt(player) then
		-- Or someone who can't be moved could hold the flag forever.
		return "You count once fights are on in Settings, and a moment after you arrive."
	end
	local obstacle = TerritoryServerService:GetObstacle(id, gang.Id)
	return obstacle and NOTES[obstacle]
end

local function getPeople(id: string): { Player }
	local people = {}
	for _, player in Players:GetPlayers() do
		if isAtFlag(player, id) then
			local note = getNote(player, id)
			player:SetAttribute(NOTE_ATTRIBUTE, note or "")
			if not note then
				table.insert(people, player)
			end
		end
	end
	return people
end

local function notifyGang(gangId: string, message: string)
	for _, player in Players:GetPlayers() do
		local gang = GangServerService:GetGang(player)
		if gang and gang.Id == gangId then
			InteractionServerService:Notify(player, message)
		end
	end
end

local function getGangIds(): { string }
	local ids = {} :: { string }
	for _, player in Players:GetPlayers() do
		local gang = GangServerService:GetGang(player)
		if gang and not table.find(ids, gang.Id) then
			table.insert(ids, gang.Id)
		end
	end
	return ids
end

local function findName(gangId: string): string
	for _, player in Players:GetPlayers() do
		local gang = GangServerService:GetGang(player)
		if gang and gang.Id == gangId then
			return gang.Name
		end
	end
	return ""
end

local function show(id: string, state: TerritoryServerService.State)
	local entry, holder, contest = entries[id], state.Holder, state.Contest
	local emblem = if holder then holder.Emblem else ""
	local color = if holder then holder.Color else ""
	if entry:GetAttribute("Emblem") ~= emblem or entry:GetAttribute("Color") ~= color then
		flags[id].Show(emblem, if holder then GangCatalog.getColor(color) else FREE_COLOR)
	end
	-- Only what differs is sent to players.
	entry:SetAttribute("HolderName", if holder then holder.Name else "")
	entry:SetAttribute("LockedUntil", if holder then holder.LockedUntil else 0)
	entry:SetAttribute("Color", color)
	entry:SetAttribute("Emblem", emblem)
	entry:SetAttribute("HolderId", if holder then holder.GangId else "")
	if entry:GetAttribute("ChallengerId") ~= (contest.GangId or "") then
		entry:SetAttribute(
			"ChallengerName",
			if contest.GangId then findName(contest.GangId) else ""
		)
		entry:SetAttribute("ChallengerId", contest.GangId or "")
	end
	entry:SetAttribute("Progress", math.round(contest.Progress * 100) / 100)
	entry:SetAttribute("Status", state.Status)
end

local function toGang(gang: GangRules.Gang): TerritoryRules.Gang
	return { Id = gang.Id, Name = gang.Name, Emblem = gang.Emblem, Color = gang.Color }
end

function Module:Init()
	local folder = Instance.new("Folder")
	folder.Name = "Territories"
	local ids = {}
	for _, territory in TerritoryCatalog.Territories do
		local flag = TerritoryFlag.build(territory.Name, territory.Flag, TerritoryCatalog.Radius)
		local entry = Instance.new("Configuration")
		entry.Name = territory.Id
		entry:SetAttribute("Name", territory.Name)
		entry:SetAttribute("Position", flag.Position)
		entry:SetAttribute("Center", territory.Center)
		entry.Parent = folder
		flags[territory.Id], entries[territory.Id] = flag, entry
		names[territory.Id] = territory.Name
		show(territory.Id, { Contest = { Progress = 0 }, Status = "Quiet" })
		table.insert(ids, territory.Id)
	end
	folder.Parent = ReplicatedStorage
	TerritoryServerService:Configure({
		Ids = ids,
		Pay = TerritoryCatalog.Pay,
		GetPeople = getPeople,
		GetGang = function(player)
			local gang = GangServerService:GetGang(player)
			return gang and toGang(gang)
		end,
		GetGangIds = getGangIds,
		IsReady = GangStore.isOpen,
		ReadAsync = function()
			return GangStore.readAsync(TerritoryCatalog.StoreKey)
		end,
		UpdateAsync = function(change)
			return GangStore.updateAsync(TerritoryCatalog.StoreKey, change)
		end,
		AddFundsAsync = function(gangId, amount)
			return GangServerService:AddFundsAsync(gangId, amount)
		end,
		NotifyGang = notifyGang,
		GetName = function(id)
			return names[id]
		end,
		OnChanged = show,
	})
	GangServerService:ObserveGang(function(gang)
		task.spawn(function()
			TerritoryServerService:FollowAsync(toGang(gang), gang.IsGone == true)
		end)
	end)
	CombatServerService:ObserveHit(function(hit)
		if hit.IsKnockout then
			-- Until then, whoever knocked them out can't hurt them.
			returnsAt[hit.Victim] = os.clock() + CombatServerService.SparedSeconds
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		returnsAt[player] = nil
	end)
end

return Module

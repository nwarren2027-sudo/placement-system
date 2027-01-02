--!strict

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")

const CombatCatalog = require("./CombatCatalog")
const CombatServerService = require("../SystemPackage/CombatServerService")
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const InventoryServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/SystemPackage/InventoryServerService"
)
const JobProps =
	require("@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/Implementation/JobProps")
const RobberyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/RobberySystem/SystemPackage/RobberyServerService"
)

const TARGET_TAG = "CombatTarget"
const REST_SECONDS = 5
-- From the ground to the middle of someone standing on it.
const STAND_HEIGHT = 3

const ARMOR_SECONDS = 1

local Module = {}

local function getEquipped(player: Player, slot: string): string
	local data = DataServerService:GetData(player)
	return data and (data.Inventory.Equipped :: { [string]: string? })[slot] or ""
end

-- For the player's screen.
local function showArmor(player: Player)
	player:SetAttribute("MaxArmor", CombatCatalog.Armor[getEquipped(player, "Body")] or 0)
	player:SetAttribute("Armor", CombatServerService:GetArmor(player))
end

local function watchArmorAsync()
	while true do
		for _, player in Players:GetPlayers() do
			showArmor(player)
		end
		task.wait(ARMOR_SECONDS)
	end
end

local function getTargets(): { Model }
	local targets = CollectionService:GetTagged(TARGET_TAG) :: { any }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(targets, player.Character)
		end
	end
	return targets
end

local function placePartnerAsync(partner: { Name: string, Position: Vector3, Look: number })
	while true do
		local person = JobProps.createPersonAsync(partner.Name, partner.Look, partner.Position)
		local standing = CFrame.new(partner.Position + Vector3.yAxis * STAND_HEIGHT)
			* CFrame.Angles(0, math.pi, 0)
		person:PivotTo(standing)
		person:SetAttribute("Interaction", "CombatHelp")
		person.Parent = workspace
		CollectionService:AddTag(person, "Interactable")
		CollectionService:AddTag(person, TARGET_TAG)
		local humanoid = person:FindFirstChildOfClass("Humanoid") :: Humanoid
		humanoid.BreakJointsOnDeath = false
		humanoid.Died:Wait()
		-- Lies down for a moment, and then someone fresh takes over.
		person:PivotTo(
			standing * CFrame.new(0, 1 - STAND_HEIGHT, 0) * CFrame.Angles(math.pi / 2, 0, 0)
		)
		task.wait(REST_SECONDS)
		person:Destroy()
	end
end

local function onPlayerAdded(player: Player)
	local function onCharacterAdded(character: Model)
		CombatServerService:Shield(player)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			-- Someone who is knocked out falls over in one piece.
			humanoid.BreakJointsOnDeath = false
		end
	end
	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		task.spawn(onCharacterAdded, player.Character)
	end
end

function Module:Init()
	CombatServerService:Configure({
		GetAttack = function(player)
			return CombatCatalog.Attacks[getEquipped(player, "Hands")] or CombatCatalog.Fists
		end,
		GetArmor = function(player)
			return CombatCatalog.Armor[getEquipped(player, "Body")] or 0
		end,
		GetTargets = getTargets,
		GetPlayer = function(character)
			return Players:GetPlayerFromCharacter(character)
		end,
		IsSafe = CombatCatalog.isSafe,
		IsPeaceful = function(player)
			local data = DataServerService:GetData(player)
			if data and RobberyServerService:IsRobbing(player) then
				return false
			end
			-- Nobody can be hurt before their save has loaded.
			return not data or (data.Settings :: { [string]: string }).Fights == "Off"
		end,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
	})
	CombatServerService:ObserveHit(function(hit)
		showArmor(hit.Victim)
	end)
	InventoryServerService:ObserveEquipment(showArmor)
	InteractionServerService:Register("CombatHelp", {
		ActionText = "Learn to fight",
		ObjectText = "Practice partner",
		MaxDistance = 9,
		Use = function()
			return "👊 Press Q, the right trigger, or the fist button to hit. Go on, I can take it!"
		end,
	})
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

function Module:Start()
	task.spawn(watchArmorAsync)
	for _, partner in CombatCatalog.Partners do
		task.spawn(placePartnerAsync, partner)
	end
end

return Module

--!strict

const Debris = game:GetService("Debris")
const Players = game:GetService("Players")
const TweenService = game:GetService("TweenService")

const BusinessCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Economy/BusinessSystem/Implementation/BusinessCatalog"
)
const CombatCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/CombatSystem/Implementation/CombatCatalog"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const JobPlanner = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/Implementation/JobPlanner"
)
const JobServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/SystemPackage/JobServerService"
)
const RobberyCatalog = require("./RobberyCatalog")
const RobberyServerService = require("../SystemPackage/RobberyServerService")
const ShopServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/ShopSystem/SystemPackage/ShopServerService"
)
const VaultScene = require("./VaultScene")
const WantedServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PoliceSystem/SystemPackage/WantedServerService"
)

local Module = {}

local function createPlace(
	name: string,
	position: Vector3,
	reward: number,
	rules: typeof(RobberyCatalog.Store)
): RobberyServerService.Place
	return {
		Id = name,
		Name = name,
		Position = position,
		Reward = reward,
		RoundCount = rules.RoundCount,
		FirstLength = rules.FirstLength,
		Seconds = rules.Seconds,
		MinCrew = rules.MinCrew,
		MaxCrew = rules.MaxCrew,
		Cooldown = rules.Cooldown,
	}
end

local function findPlace(player: Player): RobberyServerService.Place?
	local shop = ShopServerService:GetOpen(player)
	if not shop then
		return nil
	end
	local businessId = BusinessCatalog.findByName(shop.Name)
	local business = businessId and BusinessCatalog.Businesses[businessId]
	return createPlace(
		shop.Name,
		shop.Position,
		business and RobberyCatalog.Rewards[business.Kind] or RobberyCatalog.Reward,
		RobberyCatalog.Store
	)
end

local function getProblem(player: Player, place: RobberyServerService.Place): string?
	local data = DataServerService:GetData(player)
	local held = data and (data.Inventory.Equipped :: { [string]: string? }).Hands
	local businessId = BusinessCatalog.findByName(place.Name)
	if RobberyCatalog.Unreachable[place.Name] then
		return "🎭 There's nowhere to run to on this island."
	elseif not held or not CombatCatalog.Attacks[held] then
		return "🎭 You need gear in your hands. Harbor Outfitters sells some."
	elseif data and businessId and data.Businesses.Owned[businessId] then
		return "🎭 You can't rob your own business."
	elseif WantedServerService:GetLevel(player) > 0 then
		return "🚨 The police are after you. Lose them first."
	elseif JobServerService:GetShift(player) then
		return "Finish or quit the work you have first."
	end
	return nil
end

-- Flashes once a second, which is slow enough for everyone to look at.
local function soundAlarm(position: Vector3)
	local part = Instance.new("Part")
	part.Name = "Alarm"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one
	part.Position = position + Vector3.yAxis * 6
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 60, 60)
	light.Range = 32
	light.Brightness = 1.2
	light.Parent = part
	TweenService:Create(
		light,
		TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Brightness = 0 }
	):Play()
	local sound = Instance.new("Sound")
	sound.SoundId = RobberyCatalog.AlarmSound
	sound.Looped = true
	sound.Volume = 0.35
	sound.RollOffMaxDistance = 220
	sound.Parent = part
	part.Parent = workspace
	sound:Play()
	Debris:AddItem(part, RobberyCatalog.AlarmSeconds)
end

local function onStage(
	crew: { Player },
	place: RobberyServerService.Place,
	stage: RobberyServerService.Stage
)
	if stage ~= "Started" then
		return
	end
	soundAlarm(place.Position)
	local businessId = BusinessCatalog.findByName(place.Name)
	for _, other in Players:GetPlayers() do
		if table.find(crew, other) then
			continue
		end
		local data = DataServerService:GetData(other)
		local isOwner = businessId and data and data.Businesses.Owned[businessId] ~= nil
		InteractionServerService:Notify(
			other,
			`🚨 {place.Name} is being robbed!`
				.. (if isOwner then " Insurance covers it. Your business loses nothing." else "")
		)
	end
end

-- The map marks these registers as shops, and nothing is for sale there.
local function addCrewPlaces()
	for _, register in InteractionServerService:GetTargets("Register") do
		for name in RobberyCatalog.CrewPlaces do
			if register:FindFirstAncestor(name) then
				register:SetAttribute("Interaction", "CrewRobbery")
				register:SetAttribute("Place", name)
			end
		end
	end
	InteractionServerService:Register("CrewRobbery", {
		ActionText = "Plan a robbery",
		ObjectText = `Takes {RobberyCatalog.Crew.MinCrew} to {RobberyCatalog.Crew.MaxCrew} players`,
		MaxDistance = 9,
		Use = function(player, register)
			local name = register:GetAttribute("Place") :: string
			local reward = RobberyCatalog.CrewPlaces[name]
			return if reward
				then RobberyServerService:Join(
					player,
					createPlace(name, register:GetPivot().Position, reward, RobberyCatalog.Crew)
				)
				else nil
		end,
	})
end

local function addBanks()
	local places = {} :: { [string]: RobberyServerService.Place? }
	for _, door in InteractionServerService:GetTargets("Vault") do
		local name = if door:IsA("Model") then VaultScene.add(door) else nil
		local bank = name and RobberyCatalog.Banks[name]
		if name and bank then
			local place = createPlace(name, door:GetPivot().Position, bank.Reward, bank)
			place.Difficulty, place.Vault = bank.Difficulty, bank.Vault
			places[name] = place
			door:SetAttribute("Bank", name)
		end
	end
	InteractionServerService:Register("Vault", {
		ActionText = "Plan a heist",
		ObjectText = "Takes 2 to 4 players",
		MaxDistance = 10,
		Use = function(player, door)
			local place = places[door:GetAttribute("Bank") :: string]
			return if place then RobberyServerService:Join(player, place) else nil
		end,
	})
	local function registerSpot(kind: string, actionText: string, objectText: string)
		InteractionServerService:Register(kind, {
			ActionText = actionText,
			ObjectText = objectText,
			MaxDistance = 7,
			Use = function(player, spot)
				local place = places[spot:GetAttribute("Bank") :: string]
				if not place then
					return nil
				end
				local index = spot:GetAttribute("Index") :: number
				local isUsedUp, message = RobberyServerService:UseSpot(player, place, index)
				if isUsedUp then
					spot:Destroy()
				end
				return message
			end,
		})
	end
	registerSpot("VaultSwitch", "Hack", "All together!")
	registerSpot("VaultCash", "Grab", "Bag of cash")
end

function Module:Init()
	RobberyServerService:Configure({
		FindPlace = findPlace,
		GetProblem = getProblem,
		GetState = function(player)
			local data = DataServerService:GetData(player)
			return data and data.Crime
		end,
		StartGetaway = function(player, place, take, onEnded)
			local plan = JobPlanner.createGetawayPlan(place.Position, take, onEnded)
			if not plan then
				return false
			end
			JobServerService:StartPlan(player, "Getaway", plan)
			return true
		end,
		SetScene = function(place, scene)
			VaultScene.set(place.Name, scene, if place.Vault then place.Vault.LootCount else 0)
		end,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		OnChanged = function(player)
			DataServerService:SaveSoon(player)
		end,
	})
	RobberyServerService:ObserveStage(onStage)
	addCrewPlaces()
	addBanks()
end

return Module

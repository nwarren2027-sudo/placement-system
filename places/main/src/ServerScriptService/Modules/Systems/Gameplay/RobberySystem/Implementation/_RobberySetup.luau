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

local Module = {}

local function findPlace(player: Player): RobberyServerService.Place?
	local shop = ShopServerService:GetOpen(player)
	if not shop then
		return nil
	end
	local businessId = BusinessCatalog.findByName(shop.Name)
	local business = businessId and BusinessCatalog.Businesses[businessId]
	return {
		Id = shop.Name,
		Name = shop.Name,
		Position = shop.Position,
		Reward = business and RobberyCatalog.Rewards[business.Kind] or RobberyCatalog.Reward,
		RoundCount = RobberyCatalog.RoundCount,
		Seconds = RobberyCatalog.Seconds,
	}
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
	player: Player,
	place: RobberyServerService.Place,
	stage: RobberyServerService.Stage
)
	if stage ~= "Started" then
		return
	end
	soundAlarm(place.Position)
	local businessId = BusinessCatalog.findByName(place.Name)
	for _, other in Players:GetPlayers() do
		if other == player then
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
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		OnChanged = function(player)
			DataServerService:SaveSoon(player)
		end,
	})
	RobberyServerService:ObserveStage(onStage)
end

return Module

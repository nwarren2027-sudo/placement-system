--!strict

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")

const CosmeticServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/CosmeticSystem/SystemPackage/CosmeticServerService"
)
const CustodyServerService = require("../SystemPackage/CustodyServerService")
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const InventoryServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/SystemPackage/InventoryServerService"
)
const JobServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/SystemPackage/JobServerService"
)
const PrisonCatalog = require("./PrisonCatalog")
const PrisonNetwork = require("../SystemPackage/PrisonNetwork")
const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")
const Uniform = require("./Uniform")
const WorkoutServerService = require("../SystemPackage/WorkoutServerService")
const moveCharacterAsync = require("@game/ServerScriptService/Modules/Utilities/moveCharacterAsync")

const DUTY = "PrisonDuty"
const CHECK_SECONDS = 1

local Module = {}

-- The character each prisoner was last inside with.
local hasArrived = {} :: { [Player]: Model? }
local limiter = RateLimiter.new(10)

local function notify(player: Player, message: string)
	InteractionServerService:Notify(player, message)
end

local function takeBelongings(player: Player)
	local data = DataServerService:GetData(player)
	if not data then
		return
	end
	local belongings = {}
	for _, id in table.clone(data.Inventory.Equipped) :: { [string]: string } do
		table.insert(belongings, id)
		InventoryServerService:SetEquipped(player, id, false)
	end
	data.Crime.Belongings = belongings
end

local function returnBelongings(player: Player)
	local data = DataServerService:GetData(player)
	if not data then
		return
	end
	-- Anything given away or sold since then stays off.
	for _, id in data.Crime.Belongings or {} do
		InventoryServerService:SetEquipped(player, id, true)
	end
	data.Crime.Belongings = nil
end

local function onArrested(player: Player)
	JobServerService:Quit(player)
	takeBelongings(player)
	hasArrived[player] = nil
	notify(player, "🚔 You're under arrest. Work or train in prison to leave sooner.")
	DataServerService:SaveSoon(player)
end

local function onReleased(player: Player)
	hasArrived[player] = nil
	WorkoutServerService:Stop(player)
	local shift = JobServerService:GetShift(player)
	if shift and shift.JobId == DUTY then
		JobServerService:Quit(player)
	end
	returnBelongings(player)
	DataServerService:SaveSoon(player)
	task.spawn(function()
		local character = player.Character
		moveCharacterAsync(player, PrisonCatalog.Return)
		notify(player, "🌴 You're free, and you have your belongings back. Stay out of trouble!")
		if character then
			Uniform.removeAsync(character)
			CosmeticServerService:Refresh(player)
		end
	end)
end

-- Brings in anyone who is held and not inside, whatever took them out.
local function keepInside(player: Player)
	local character, position = player.Character, Reach.getPosition(player)
	if not character or not position or player:GetAttribute("IsMoving") then
		return
	end
	if player:HasAppearanceLoaded() then
		task.spawn(Uniform.wearAsync, character)
	end
	if PrisonCatalog.isInside(position) then
		hasArrived[player] = character
		return
	end
	if hasArrived[player] == character then
		notify(player, "🚧 You can't leave until your time is over.")
	end
	task.spawn(moveCharacterAsync, player, PrisonCatalog.Arrival)
end

local function startDuty(player: Player, dutyId: string): string?
	local duty = PrisonCatalog.Duties[dutyId]
	if not duty then
		return nil
	end
	local steps = {}
	for _, step in duty.Steps do
		table.insert(steps, {
			Kind = "Use" :: "Use",
			Text = step.Text,
			Place = step.Place,
			Position = step.Position,
			Action = step.Action,
			Seconds = step.Seconds,
			Carry = step.Carry,
		})
	end
	JobServerService:StartPlan(player, DUTY, {
		Steps = steps,
		Pay = 0,
		Finish = function()
			local removed = CustodyServerService:Reduce(player, PrisonCatalog.DutySeconds)
			notify(player, `{duty.Icon} Good work! That's {removed} seconds off your time.`)
			return true
		end,
	})
	return nil
end

-- The models there are furniture, so each spot gets an invisible part for its button.
local function createSpot(kind: string, position: Vector3, duty: string?)
	local part = Instance.new("Part")
	part.Name = kind
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one
	part.Position = position
	part:SetAttribute("Interaction", kind)
	if duty then
		local details = PrisonCatalog.Duties[duty] :: any
		part:SetAttribute("Duty", duty)
		part:SetAttribute("ObjectText", `{details.Icon} {details.Name} duty`)
	end
	part.Parent = workspace
	CollectionService:AddTag(part, "Interactable")
end

local function registerSpots()
	local function canUse(player: Player): (boolean, string?)
		return CustodyServerService:IsHeld(player), "Only people serving time can do this."
	end
	InteractionServerService:Register(DUTY, {
		ActionText = "Help out",
		ObjectText = "Prison duty",
		MaxDistance = 9,
		CanUse = canUse,
		Use = function(player, spot)
			return startDuty(player, spot:GetAttribute("Duty") :: string)
		end,
	})
	InteractionServerService:Register("PrisonBench", {
		ActionText = "Work out",
		ObjectText = "🏋️ Bench press",
		MaxDistance = 8,
		CanUse = canUse,
		Use = function(player, spot)
			return WorkoutServerService:Begin(player, spot:GetPivot().Position)
		end,
	})
	for dutyId, duty in PrisonCatalog.Duties do
		createSpot(DUTY, (duty :: any).Position, dutyId)
	end
	for _, position in PrisonCatalog.Benches do
		createSpot("PrisonBench", position)
	end
end

function Module:Init()
	CustodyServerService:Configure({
		GetRecord = function(player)
			local data = DataServerService:GetData(player)
			return data and data.Crime
		end,
		OnArrested = onArrested,
		OnChanged = function(player, endsAt)
			player:SetAttribute("CustodyEndsAt", endsAt)
		end,
		OnReleased = onReleased,
	})
	WorkoutServerService:Configure({
		OnFinished = function(player)
			local removed = CustodyServerService:Reduce(player, PrisonCatalog.WorkoutSeconds)
			notify(player, `🏋️ Strong! That's {removed} seconds off your time.`)
		end,
	})
	registerSpots()
	PrisonNetwork.Request.OnServerEvent:Connect(function(player, action: unknown, value: unknown)
		if not limiter:Allow(player) then
			return
		elseif action == "Release" then
			CustodyServerService:Release(player)
		elseif action == "Lift" then
			WorkoutServerService:Lift(player, value)
		elseif action == "Stop" then
			WorkoutServerService:Stop(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		hasArrived[player] = nil
	end)
end

function Module:Start()
	task.spawn(function()
		while true do
			task.wait(CHECK_SECONDS)
			for _, player in Players:GetPlayers() do
				CustodyServerService:Update(player)
				if CustodyServerService:IsHeld(player) then
					keepInside(player)
				end
			end
		end
	end)
end

return Module

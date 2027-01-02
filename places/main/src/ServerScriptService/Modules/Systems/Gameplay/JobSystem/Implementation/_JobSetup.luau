--!strict

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")

const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const JobCatalog = require("./JobCatalog")
const JobPlanner = require("./JobPlanner")
const JobProps = require("./JobProps")
const JobServerService = require("../SystemPackage/JobServerService")
const JobSites = require("./JobSites")
const ParkingStalls = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/GarageSystem/SystemPackage/ParkingStalls"
)
const VehicleServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/SystemPackage/VehicleServerService"
)
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

-- What a player's current run has put in the world.
type Scene = {
	Plan: JobServerService.Plan?,
	Marker: BasePart?,
	Props: { { Model: Model, LastStep: number } },
	-- The name shows who is expected while they are still being made.
	RiderName: string?,
	Rider: Model?,
	Carry: string?,
	Action: string,
}

const MAP_NAME = "SolmareBay"
-- How long a passenger stays beside the taxi after getting out.
const GOODBYE_SECONDS = 5
const PHASE_ACTIONS = { Waiting = "Wait for a bite...", Bite = "Reel it in!" }

local Module = {}

local scenes = {} :: { [Player]: Scene? }

local function getScene(player: Player): Scene
	local scene: Scene = scenes[player] or { Props = {}, Action = "" }
	scenes[player] = scene
	return scene
end

-- A box on a driver's lap would be in the way, so it shows only on foot.
local function showCarried(player: Player)
	const character = player.Character
	const humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return
	end
	const scene = scenes[player]
	if scene and scene.Carry and not humanoid.SeatPart then
		JobProps.carry(character, scene.Carry)
	else
		JobProps.stopCarrying(character)
	end
end

local function removeRider(scene: Scene)
	const rider = scene.Rider
	scene.Rider = nil
	scene.RiderName = nil
	if not rider then
		return
	end
	const humanoid = rider:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.SeatPart then
		humanoid.Sit = false
		task.delay(GOODBYE_SECONDS, function()
			rider:Destroy()
		end)
	else
		rider:Destroy()
	end
end

local function waitForRiderAsync(scene: Scene, name: string, look: number, position: Vector3)
	scene.RiderName = name
	const person = JobProps.createPersonAsync(name, look, position)
	-- The run can move on while the clothes load.
	if scene.RiderName == name and not scene.Rider then
		scene.Rider = person
		person.Parent = workspace
	else
		person:Destroy()
	end
end

local function seatRider(scene: Scene, vehicle: Model)
	const rider = scene.Rider
	const root = rider and rider.PrimaryPart
	if rider and root then
		root.Anchored = false
		if not VehicleServerService:SeatPassenger(rider, vehicle) then
			removeRider(scene)
		end
	end
end

local function clearRun(player: Player)
	const scene = scenes[player]
	if not scene then
		return
	end
	scenes[player] = nil
	if scene.Marker then
		scene.Marker:Destroy()
	end
	for _, prop in scene.Props do
		prop.Model:Destroy()
	end
	removeRider(scene)
	showCarried(player)
end

local function showStep(player: Player, shift: JobServerService.Shift)
	const scene = getScene(player)
	const step = shift.Plan.Steps[shift.Index]
	if scene.Plan ~= shift.Plan then
		scene.Plan = shift.Plan
		const props: { JobServerService.Prop } = shift.Plan.Props or {}
		for _, prop in props do
			const model = JobProps.create(prop.Model, prop.Frame)
			if model then
				if prop.IsSmoking then
					JobProps.addSmoke(model)
				end
				table.insert(scene.Props, { Model = model, LastStep = prop.LastStep })
			end
		end
	end
	for index = #scene.Props, 1, -1 do
		if scene.Props[index].LastStep < shift.Index then
			scene.Props[index].Model:Destroy()
			table.remove(scene.Props, index)
		end
	end
	if scene.Marker then
		scene.Marker:Destroy()
		scene.Marker = nil
	end
	if step.Kind ~= "Drive" then
		scene.Action = step.Action or "Work"
		scene.Marker = JobProps.createMarker(player, step.Position, scene.Action, step.Place)
	end
	scene.Carry = step.Carry
	showCarried(player)
	const rider = step.Rider
	if rider and rider.IsAboard and shift.Vehicle then
		seatRider(scene, shift.Vehicle)
	else
		removeRider(scene)
		if rider then
			task.spawn(waitForRiderAsync, scene, rider.Name, rider.Look, step.Position)
		end
	end
end

local function showPhase(player: Player, phase: string?)
	const scene = scenes[player]
	if scene and scene.Marker then
		const text = if phase then PHASE_ACTIONS[phase] else nil
		InteractionServerService:SetActionText(scene.Marker, text or scene.Action)
	end
end

local function lendVehicle(player: Player, jobId: string, board: Vector3): Model?
	const job = JobCatalog.Jobs[jobId]
	local lot, lotDistance = nil :: Instance?, math.huge
	for _, target in InteractionServerService:GetTargets("JobBoard") do
		const distance = (target:GetPivot().Position - board).Magnitude
		if distance < lotDistance then
			lot, lotDistance = target.Parent, distance
		end
	end
	const frame = lot and ParkingStalls.find(lot, board)
	const vehicle = if job
			and job.Vehicle
			and frame
		then VehicleServerService:Spawn(job.Vehicle, frame)
		else nil
	if job and vehicle then
		vehicle:SetAttribute("Interaction", "JobVehicle")
		vehicle:SetAttribute("ObjectText", `{player.DisplayName}'s work vehicle`)
		vehicle:SetAttribute("JobOwner", player.UserId)
		CollectionService:AddTag(vehicle, "Interactable")
	end
	return vehicle
end

local function pay(player: Player, jobId: string, amount: number): boolean
	const job = JobCatalog.Jobs[jobId] :: JobCatalog.Job
	const bonus = math.round(amount * JobServerService:GetBonus(jobId))
	if not CurrencyServerService:Grant(player, amount + bonus, `{job.Name} pay`) then
		return false
	end
	DataServerService:SaveSoon(player)
	local extra = if job.Tip and amount > job.Pay then " with a tip for being quick" else ""
	if bonus > 0 then
		extra ..= `, {formatMoney(bonus)} of it extra`
	end
	InteractionServerService:Notify(
		player,
		`{job.Icon} You earned {formatMoney(amount + bonus)}{extra}.{if JobServerService:GetShift(
				player
			)
			then " Keep going, or press Quit to stop."
			else ""}`
	)
	return true
end

local function watchCharacter(player: Player, character: Model)
	const humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid then
		humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
			showCarried(player)
		end)
	end
end

function Module:Init()
	JobServerService:Configure({
		CreatePlan = JobPlanner.createPlan,
		LendVehicle = lendVehicle,
		TakeVehicle = function(vehicle)
			VehicleServerService:Remove(vehicle)
		end,
		GetDriven = function(player, vehicle)
			if VehicleServerService:GetDriver(vehicle) ~= player then
				return nil, 0
			end
			const chassis = vehicle.PrimaryPart
			const speed = if chassis then chassis.AssemblyLinearVelocity.Magnitude else 0
			return vehicle:GetPivot().Position, speed
		end,
		ShowStep = showStep,
		ShowPhase = showPhase,
		ClearRun = clearRun,
		Pay = pay,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
	})
	InteractionServerService:Register("JobBoard", {
		ActionText = "Find work",
		ObjectText = "Job board",
		MaxDistance = 9,
		Use = function(player, target)
			JobServerService:OpenBoard(player, target:GetPivot().Position)
			return nil
		end,
	})
	local function isOwner(player: Player, target: PVInstance): boolean
		return target:GetAttribute("JobOwner") == player.UserId
	end
	InteractionServerService:Register("JobSpot", {
		ActionText = "Work",
		ObjectText = "Work",
		MaxDistance = 8,
		CanUse = function(player, target)
			return isOwner(player, target), "That's someone else's work."
		end,
		Use = function(player)
			return JobServerService:UseSpot(player)
		end,
	})
	InteractionServerService:Register("JobVehicle", {
		ActionText = "Get in",
		ObjectText = "Work vehicle",
		MaxDistance = 13,
		CanUse = function(player, target)
			return isOwner(player, target), "That's someone else's work vehicle."
		end,
		Use = function(player, target)
			const didEnter = VehicleServerService:Enter(player, target :: Model)
			return if didEnter then nil else "There's no free seat."
		end,
	})
	local function onPlayerAdded(player: Player)
		player.CharacterAdded:Connect(function(character)
			watchCharacter(player, character)
		end)
		if player.Character then
			task.spawn(watchCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

function Module:Start()
	const map = workspace:FindFirstChild(MAP_NAME)
	if map then
		JobSites.scan(map)
		task.spawn(JobSites.dropUnreachableAsync)
	end
end

return Module

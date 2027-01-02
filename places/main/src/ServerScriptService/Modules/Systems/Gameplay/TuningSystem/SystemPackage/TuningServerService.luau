--!strict

--[[
	Work done on the car a player has out: paint, parts, upgrades, and repairs, at a service
	point. Also wears cars down as they are driven.
]]

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")

const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")
const TuningNetwork = require("./TuningNetwork")
const Wear = require("./Wear")

type Car = { Model: string, [string]: any }
export type Offer = {
	Price: number,
	-- What to write on the receipt.
	Name: string,
	-- The field of the saved car this sets, and its new value. Nil is as new.
	Key: string,
	Value: (string | number)?,
}
export type Config = {
	-- The saved record and the model of the car the player has out.
	GetCarOut: (player: Player) -> (Car?, Model?),
	GetPlayersWithCarOut: () -> { Player },
	-- What an option would do to this car, or nil when it can't have it.
	GetOffer: (car: Car, kind: string, option: string) -> Offer?,
	-- Charges the player and calls deliver, both or neither.
	Purchase: (
		player: Player,
		price: number,
		text: string,
		deliver: () -> (boolean, string?)
	) -> (boolean, string?),
	-- Shows the car as its record now says.
	Rebuild: (player: Player) -> (),
	Notify: (player: Player, message: string) -> (),
}
type Motion = { Model: Model, Velocity: Vector3, Jolt: number, Time: number }

const VISIT_DISTANCE = 16
-- From the service point to the car.
const CAR_DISTANCE = 50
const CONDITION = "Condition"
const SMOKE_NAME = "WornSmoke"
const SMOKE_CONDITION = 35

local Module = {}

local config = nil :: Config?
local visits = {} :: { [Player]: Vector3? }
local motions = {} :: { [Player]: Motion? }
local limiter = RateLimiter.new(10)

local function getConfig(): Config
	if not config then
		error("TuningServerService:Configure must be called first")
	end
	return config
end

--[[
	Sets whose cars to work on and what the work costs. Call it once, from a setup's Init.
]]
function Module:Configure(newConfig: Config)
	config = newConfig
end

-- The car the player has parked at a service point, or what stops them.
local function getCarAt(player: Player, position: Vector3): (Car?, string?)
	local car, model = getConfig().GetCarOut(player)
	if not car or not model then
		return nil, "Bring one of your own cars here first."
	end
	if (model:GetPivot().Position - position).Magnitude > CAR_DISTANCE then
		return nil, "Park your car closer first."
	end
	return car, nil
end

--[[
	Lets the player order work while they stay near this position, and opens the screen
	for it. Returns what stops them, if anything.
]]
function Module:Open(player: Player, position: Vector3): string?
	local car, problem = getCarAt(player, position)
	if not car then
		return problem
	end
	visits[player] = position
	TuningNetwork.Opened:FireClient(player, position, VISIT_DISTANCE)
	return nil
end

--[[
	Does one piece of work on the player's car. Only the choice comes from the client: the
	car is the one they have out, and the price is the server's.
]]
function Module:Buy(player: Player, kind: string, option: string): (boolean, string?)
	local settings = getConfig()
	local position = visits[player]
	if not position or not Reach.isNear(player, position, VISIT_DISTANCE) then
		return false, "You're too far from the service point."
	end
	local car, problem = getCarAt(player, position)
	if not car then
		return false, problem
	end
	local offer = settings.GetOffer(car, kind, option)
	if not offer then
		return false, nil
	end
	local wasBought, refusal = settings.Purchase(player, offer.Price, offer.Name, function()
		car[offer.Key] = offer.Value
		return true, nil
	end)
	if not wasBought then
		return false, refusal
	end
	settings.Rebuild(player)
	return true, `Done: {offer.Name}.`
end

--[[
	Handles one request from a client. Nothing in it is trusted.
]]
function Module:HandleRequest(player: Player, kind: unknown, option: unknown)
	if not limiter:Allow(player) or typeof(kind) ~= "string" or typeof(option) ~= "string" then
		return
	end
	local _, message = Module:Buy(player, kind, option)
	if message then
		getConfig().Notify(player, message)
	end
end

local function showCondition(model: Model, condition: number)
	model:SetAttribute(CONDITION, math.ceil(condition))
	local chassis = model.PrimaryPart
	local smoke = chassis and chassis:FindFirstChild(SMOKE_NAME)
	if condition > SMOKE_CONDITION or not chassis then
		return
	end
	if not smoke then
		local attachment = Instance.new("Attachment")
		attachment.Name = SMOKE_NAME
		attachment.Position = Vector3.new(0, chassis.Size.Y / 2, -chassis.Size.Z * 0.35)
		local newSmoke = Instance.new("Smoke")
		newSmoke.Color = Color3.fromRGB(70, 70, 74)
		newSmoke.Opacity = 0.12
		newSmoke.RiseVelocity = 5
		newSmoke.Size = 0.4
		newSmoke.Parent = attachment
		attachment.Parent = chassis
	end
end

--[[
	Wears down every car that is out by how it moved since the last call. Cars get their
	velocity from the driver's device, so one that hasn't changed hasn't been heard from.
]]
function Module:UpdateWear(now: number)
	local settings = getConfig()
	for _, player in settings.GetPlayersWithCarOut() do
		local car, model = settings.GetCarOut(player)
		local chassis = model and model.PrimaryPart
		if not car or not model or not chassis then
			continue
		end
		local velocity = chassis.AssemblyLinearVelocity
		local motion = motions[player]
		if not motion or motion.Model ~= model then
			motions[player] = { Model = model, Velocity = velocity, Jolt = 0, Time = now }
			showCondition(model, car[CONDITION] or 100)
			continue
		end
		if velocity == motion.Velocity then
			continue
		end
		local loss, jolt = Wear.step(motion.Jolt, motion.Velocity, velocity, now - motion.Time)
		motion.Velocity, motion.Jolt, motion.Time = velocity, jolt, now
		local condition = math.max((car[CONDITION] or 100) - loss, 0)
		car[CONDITION] = condition
		if math.ceil(condition) ~= model:GetAttribute(CONDITION) then
			showCondition(model, condition)
		end
	end
end

function Module:Start()
	TuningNetwork.Request.OnServerEvent:Connect(function(player, kind, option)
		Module:HandleRequest(player, kind, option)
	end)
	Players.PlayerRemoving:Connect(function(player)
		visits[player] = nil
		motions[player] = nil
	end)
	RunService.PostSimulation:Connect(function()
		Module:UpdateWear(os.clock())
	end)
end

return Module

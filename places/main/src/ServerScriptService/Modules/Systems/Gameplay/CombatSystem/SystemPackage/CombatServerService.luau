--!strict

--[[
	Fights. A client only says that it swings, and which way: the server works out who is in front, if
	they may be hurt, and for how much. Nobody can be hurt in a safe place, right after
	they arrive, with fights turned off, or again and again by the same player.
]]

const Players = game:GetService("Players")

const CombatNetwork = require("./CombatNetwork")
const CombatTypes = require("./CombatTypes")

export type Config = {
	-- What the player swings with right now.
	GetAttack: (player: Player) -> CombatTypes.Attack,
	-- How much damage what the player wears takes for them in one fight.
	GetArmor: (player: Player) -> number,
	-- Every character that can be hit.
	GetTargets: () -> { Model },
	-- Whose character it is, or nil for one that belongs to nobody.
	GetPlayer: (character: Model) -> Player?,
	IsSafe: (position: Vector3) -> boolean,
	-- If the player turned fights off.
	IsPeaceful: (player: Player) -> boolean,
	Notify: (player: Player, message: string) -> (),
}
export type Hit = { Attacker: Player, Victim: Player, IsKnockout: boolean }
type Fighter = {
	NextSwingAt: number,
	ShieldEndsAt: number,
	FoughtAt: number,
	-- What their armor has taken in this fight.
	ArmorLost: number,
	-- Who can't be hurt by this player for now, and until when.
	Spared: { [Player]: number? },
	KnockedOutAt: number,
}

-- Swings that arrive bunched up by a slow connection still count.
const SWING_SLACK = 0.1
-- Up close, and for each stud of distance.
const MAX_HEIGHT_GAP, HEIGHT_PER_STUD = 5, 0.4
const SHIELD_SECONDS = 15
const SPARED_SECONDS = 180
-- Turning fights off in the middle of one doesn't end it.
const FIGHT_SECONDS = 30

local Module = {}

local config = nil :: Config?
local fighters = {} :: { [Player]: Fighter? }
local listeners = {} :: { (hit: Hit) -> () }

local function getConfig(): Config
	if not config then
		error("CombatServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
end

-- For the law and for records: runs the listener after each hit on a player.
function Module:ObserveHit(listener: (hit: Hit) -> ())
	table.insert(listeners, listener)
end

local function getFighter(player: Player): Fighter
	local fighter = fighters[player]
	if not fighter then
		fighter = {
			NextSwingAt = 0,
			ShieldEndsAt = 0,
			FoughtAt = -math.huge,
			ArmorLost = 0,
			Spared = {},
			KnockedOutAt = -math.huge,
		}
		fighters[player] = fighter
	end
	return fighter :: Fighter
end

-- Keeps the player from being hurt for a moment, or until they hurt someone.
function Module:Shield(player: Player)
	getFighter(player).ShieldEndsAt = os.clock() + SHIELD_SECONDS
end

function Module:IsFighting(player: Player): boolean
	return os.clock() - getFighter(player).FoughtAt < FIGHT_SECONDS
end

-- How much damage the player's armor can still take. It is whole again after a fight.
function Module:GetArmor(player: Player): number
	local whole = getConfig().GetArmor(player)
	local lost = if Module:IsFighting(player) then getFighter(player).ArmorLost else 0
	return math.max(whole - lost, 0)
end

local function isPeaceful(player: Player): boolean
	return getConfig().IsPeaceful(player) and not Module:IsFighting(player)
end

--[[
	Why the player can't take part in what gangs fight over, or nil when they can. Whoever
	takes part must be at risk: someone who can't be hurt could win anything unopposed.
]]
function Module:GetAbsence(player: Player): string?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local fighter = getFighter(player)
	-- Whoever knocked them out can't hurt them before this.
	local left = fighter.KnockedOutAt + SPARED_SECONDS - os.clock()
	if left > 0 then
		return `You were knocked out. You can join in again in {math.ceil(left)} s.`
	elseif not humanoid or humanoid.Health <= 0 then
		return "You're down."
	elseif humanoid.SeatPart then
		return "Get out of the vehicle to take part."
	elseif isPeaceful(player) then
		return "Turn on fights with players in Settings to take part."
	elseif os.clock() < fighter.ShieldEndsAt then
		return "You just got here. You can take part in a moment."
	end
	return nil
end

-- Why this player can't be hurt by the other, or nil when they can.
local function getProtection(attacker: Player, victim: Player, from: Vector3, to: Vector3): string?
	local settings = getConfig()
	local now = os.clock()
	local sparedUntil = getFighter(attacker).Spared[victim]
	if settings.IsSafe(from) or settings.IsSafe(to) then
		return "This is a safe area. Nobody can be hurt here."
	elseif isPeaceful(attacker) then
		return "Fights are off for you. You can turn them on in Settings."
	elseif isPeaceful(victim) then
		return `{victim.DisplayName} has fights turned off.`
	elseif now < getFighter(victim).ShieldEndsAt then
		return `{victim.DisplayName} just got here and can't be hurt yet.`
	elseif sparedUntil and now < sparedUntil then
		return `You already knocked out {victim.DisplayName}. Leave them alone for a while.`
	end
	return nil
end

local function getObstacle(from: Vector3, to: Vector3, ignored: { Instance }): Vector3?
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	local result = workspace:Raycast(from, to - from, params)
	return result and result.Position
end

local function getBody(character: Model): (Humanoid?, BasePart?)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return humanoid, root
	end
	return nil, nil
end

-- The closest character that way from this one, within the attack's reach.
local function findVictim(
	attacker: Model,
	root: BasePart,
	look: Vector3,
	attack: CombatTypes.Attack
): Model?
	local targets = getConfig().GetTargets()
	local best, bestDistance = nil :: Model?, attack.Reach
	for _, character in targets do
		local _, body = getBody(character)
		if character == attacker or not body then
			continue
		end
		local offset = body.Position - root.Position
		local flat = offset * Vector3.new(1, 0, 1)
		-- Two characters in the same spot have no direction between them.
		local isInFront = flat.Magnitude < 1
			or flat.Unit:Dot(look) >= math.cos(math.rad(attack.Arc / 2))
		if
			flat.Magnitude <= bestDistance
			and math.abs(offset.Y) <= math.max(MAX_HEIGHT_GAP, flat.Magnitude * HEIGHT_PER_STUD)
			and isInFront
			and not getObstacle(root.Position, body.Position, targets :: any)
		then
			best, bestDistance = character, flat.Magnitude
		end
	end
	return best
end

local function startFighting(player: Player, other: Player)
	local fighter = getFighter(player)
	if not Module:IsFighting(player) then
		getConfig().Notify(
			player,
			`👊 You're in a fight with {other.DisplayName}. You can turn fights off in Settings.`
		)
	end
	if not Module:IsFighting(player) then
		fighter.ArmorLost = 0
	end
	fighter.FoughtAt = os.clock()
end

-- Everyone sees where a shot goes, hit or miss.
local function showShot(
	character: Model,
	root: BasePart,
	look: Vector3,
	attack: CombatTypes.Attack,
	victim: Model?
)
	local from = root.Position
	local finish = from + look * attack.Reach
	if victim then
		finish = victim:GetPivot().Position
	else
		finish = getObstacle(from, finish, getConfig().GetTargets() :: any) or finish
	end
	CombatNetwork.Shot:FireAllClients(character, finish, attack.Beam)
end

local function land(player: Player, character: Model, attack: CombatTypes.Attack, aim: Vector3?)
	local _, root = getBody(character)
	if player.Character ~= character or not root then
		return
	end
	local look = (root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	if attack.Beam and aim then
		look = aim
	end
	local victimCharacter = findVictim(character, root, look, attack)
	if attack.Beam then
		showShot(character, root, look, attack, victimCharacter)
	end
	if not victimCharacter then
		return
	end
	local humanoid, body = getBody(victimCharacter)
	if not humanoid or not body then
		return
	end
	local victim = getConfig().GetPlayer(victimCharacter)
	if victim then
		local protection = getProtection(player, victim, root.Position, body.Position)
		if protection or humanoid.SeatPart then
			getConfig().Notify(player, protection or "You can't hurt someone in a vehicle.")
			return
		end
		startFighting(victim, player)
		startFighting(player, victim)
		getFighter(player).ShieldEndsAt = 0
		-- Whoever hits back is fair game again.
		getFighter(victim).Spared[player] = nil
	end
	local blocked = if victim then math.min(Module:GetArmor(victim), attack.Damage) else 0
	if victim then
		getFighter(victim).ArmorLost += blocked
	end
	local before = humanoid.Health
	humanoid:TakeDamage(attack.Damage - blocked)
	local isKnockout = humanoid.Health <= 0
	local dealt = blocked + before - humanoid.Health
	CombatNetwork.Struck:FireAllClients(victimCharacter, math.ceil(dealt), blocked > 0)
	if not victim then
		return
	end
	if isKnockout then
		getFighter(victim).KnockedOutAt = os.clock()
		getFighter(player).Spared[victim] = os.clock() + SPARED_SECONDS
		getConfig().Notify(player, `👊 You knocked out {victim.DisplayName}.`)
		getConfig().Notify(victim, `👊 {player.DisplayName} knocked you out.`)
	end
	for _, listener in listeners do
		listener({ Attacker = player, Victim = victim, IsKnockout = isKnockout })
	end
end

-- A flat direction, or nil for anything that isn't one.
local function readAim(aim: unknown): Vector3?
	if typeof(aim) ~= "Vector3" then
		return nil
	end
	local flat = aim * Vector3.new(1, 0, 1)
	-- NaN and infinity fail this too.
	if not (flat.Magnitude > 0.01 and flat.Magnitude < 1e6) then
		return nil
	end
	return flat.Unit
end

-- Swings once, if the player is ready to. Only shots use the aim.
function Module:Swing(player: Player, aim: unknown)
	local character = player.Character
	local humanoid = character and getBody(character)
	if not character or not humanoid or humanoid.SeatPart or humanoid.PlatformStand then
		return
	end
	local fighter, now = getFighter(player), os.clock()
	if now < fighter.NextSwingAt - SWING_SLACK then
		return
	end
	local attack = getConfig().GetAttack(player)
	fighter.NextSwingAt = math.max(fighter.NextSwingAt, now) + attack.Seconds
	CombatNetwork.Swung:FireAllClients(character)
	task.delay(attack.Windup, land, player, character, attack, readAim(aim))
end

function Module:Release(player: Player)
	fighters[player] = nil
	for _, fighter in fighters :: { [Player]: Fighter } do
		fighter.Spared[player] = nil
	end
end

function Module:Start()
	CombatNetwork.Swing.OnServerEvent:Connect(function(player, aim)
		Module:Swing(player, aim)
	end)
	Players.PlayerRemoving:Connect(function(player)
		Module:Release(player)
	end)
end

return Module

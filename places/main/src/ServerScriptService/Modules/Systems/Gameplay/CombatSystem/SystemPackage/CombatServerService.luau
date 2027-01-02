--!strict

--[[
	Fights. A client only says that it swings: the server works out who is in front, if
	they may be hurt, and for how much. Nobody can be hurt in a safe place, right after
	they arrive, with fights turned off, or again and again by the same player.
]]

const Players = game:GetService("Players")

const CombatNetwork = require("./CombatNetwork")
const CombatTypes = require("./CombatTypes")

export type Config = {
	-- What the player swings with right now.
	GetAttack: (player: Player) -> CombatTypes.Attack,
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
	-- Who can't be hurt by this player for now, and until when.
	Spared: { [Player]: number? },
}

-- Swings that arrive bunched up by a slow connection still count.
const SWING_SLACK = 0.1
const MAX_HEIGHT_GAP = 5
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
		fighter = { NextSwingAt = 0, ShieldEndsAt = 0, FoughtAt = -math.huge, Spared = {} }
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

local function isPeaceful(player: Player): boolean
	return getConfig().IsPeaceful(player) and not Module:IsFighting(player)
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

local function isInTheWay(from: Vector3, to: Vector3, ignored: { Instance }): boolean
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	return workspace:Raycast(from, to - from, params) ~= nil
end

local function getBody(character: Model): (Humanoid?, BasePart?)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return humanoid, root
	end
	return nil, nil
end

-- The closest character in front of this one, within the attack's reach.
local function findVictim(attacker: Model, root: BasePart, attack: CombatTypes.Attack): Model?
	local targets = getConfig().GetTargets()
	local best, bestDistance = nil :: Model?, attack.Reach
	local look = (root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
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
			and math.abs(offset.Y) <= MAX_HEIGHT_GAP
			and isInFront
			and not isInTheWay(root.Position, body.Position, targets :: any)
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
	fighter.FoughtAt = os.clock()
end

local function land(player: Player, character: Model, attack: CombatTypes.Attack)
	local _, root = getBody(character)
	local victimCharacter = root and findVictim(character, root, attack)
	if player.Character ~= character or not root or not victimCharacter then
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
	local before = humanoid.Health
	humanoid:TakeDamage(attack.Damage)
	local isKnockout = humanoid.Health <= 0
	CombatNetwork.Struck:FireAllClients(victimCharacter, math.ceil(before - humanoid.Health))
	if not victim then
		return
	end
	if isKnockout then
		getFighter(player).Spared[victim] = os.clock() + SPARED_SECONDS
		getConfig().Notify(player, `👊 You knocked out {victim.DisplayName}.`)
		getConfig().Notify(victim, `👊 {player.DisplayName} knocked you out.`)
	end
	for _, listener in listeners do
		listener({ Attacker = player, Victim = victim, IsKnockout = isKnockout })
	end
end

-- Swings once, if the player is ready to.
function Module:Swing(player: Player)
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
	task.delay(attack.Windup, land, player, character, attack)
end

function Module:Release(player: Player)
	fighters[player] = nil
	for _, fighter in fighters :: { [Player]: Fighter } do
		fighter.Spared[player] = nil
	end
end

function Module:Start()
	CombatNetwork.Swing.OnServerEvent:Connect(function(player)
		Module:Swing(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		Module:Release(player)
	end)
end

return Module

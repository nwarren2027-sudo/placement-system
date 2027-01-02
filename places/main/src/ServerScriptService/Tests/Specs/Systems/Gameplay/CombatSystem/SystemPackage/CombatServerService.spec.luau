--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const afterEach = JestGlobals.afterEach
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const PACKAGE = game.ServerScriptService.Modules.Systems.Gameplay.CombatSystem.SystemPackage
jest.mock(PACKAGE.CombatNetwork, function()
	local remote = { FireAllClients = function() end }
	return { Swing = remote, Swung = remote, Struck = remote, Shot = remote }
end)

const CombatServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/CombatSystem/SystemPackage/CombatServerService"
) :: any

const DAMAGE, SECONDS = 40, 1
-- High above the map, where nothing is in the way.
const PLACE = Vector3.new(0, 9000, 0)
-- Past the shield for new arrivals, in milliseconds.
const SHIELD = 15100
const SPARED = 180100

local attacker: any, victim: any
local safe: boolean
local peaceful: { [any]: boolean }
local knockouts: number
local armor: number
local attack: any

local function createPlayer(offset: Vector3): any
	local character = Instance.new("Model")
	Instance.new("Humanoid").Parent = character
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Position = PLACE + offset
	root.Parent = character
	return { Character = character, DisplayName = "Tester" }
end

local function getHealth(player: any): number
	return player.Character.Humanoid.Health
end

-- Swings, and waits until the next one is ready.
local function swing(player: any)
	CombatServerService:Swing(player)
	jest.advanceTimersByTime(SECONDS * 1000 + 100)
end

local function knockOut(player: any, other: any)
	for _ = 1, 3 do
		swing(player)
	end
	expect(getHealth(other) <= 0).toBe(true)
	other.Character.Humanoid:Destroy()
	Instance.new("Humanoid").Parent = other.Character
end

describe("CombatServerService", function()
	CombatServerService:ObserveHit(function(hit)
		knockouts += if hit.IsKnockout then 1 else 0
	end)

	beforeEach(function()
		jest.useFakeTimers()
		-- A character looks toward negative Z.
		attacker, victim = createPlayer(Vector3.zero), createPlayer(Vector3.new(0, 0, -4))
		safe, peaceful, knockouts, armor = false, {}, 0, 0
		attack = { Damage = DAMAGE, Seconds = SECONDS, Windup = 0.1, Reach = 6, Arc = 90 }
		CombatServerService:Configure({
			GetAttack = function()
				return attack
			end,
			GetArmor = function()
				return armor
			end,
			GetTargets = function()
				return { attacker.Character, victim.Character }
			end,
			GetPlayer = function(character)
				return if character == attacker.Character then attacker else victim
			end,
			IsSafe = function()
				return safe
			end,
			IsPeaceful = function(player)
				return peaceful[player] == true
			end,
			Notify = function() end,
		})
	end)

	afterEach(function()
		attacker.Character:Destroy()
		victim.Character:Destroy()
		jest.useRealTimers()
	end)

	it("hurts whoever is in front, by what the attack does", function()
		swing(attacker)

		expect(getHealth(victim)).toBe(100 - DAMAGE)
		expect(getHealth(attacker)).toBe(100)
	end)

	it("lands one swing at a time, however many are asked for", function()
		for _ = 1, 20 do
			CombatServerService:Swing(attacker)
		end
		jest.advanceTimersByTime(500)

		expect(getHealth(victim)).toBe(100 - DAMAGE)
	end)

	it("misses whoever is too far, behind, or behind a wall", function()
		local root = victim.Character.HumanoidRootPart
		for _, offset in { Vector3.new(0, 0, -8), Vector3.new(0, 0, 4), Vector3.new(0, 8, -4) } do
			root.Position = PLACE + offset
			swing(attacker)
		end
		root.Position = PLACE + Vector3.new(0, 0, -4)
		local wall = Instance.new("Part")
		wall.Anchored = true
		wall.Size = Vector3.new(10, 10, 1)
		wall.Position = PLACE + Vector3.new(0, 0, -2)
		wall.Parent = workspace
		swing(attacker)
		wall:Destroy()

		expect(getHealth(victim)).toBe(100)
	end)

	it("protects people in safe places, and those who turned fights off", function()
		safe = true
		swing(attacker)
		safe = false
		peaceful[victim] = true
		swing(attacker)
		peaceful = { [attacker] = true }
		swing(attacker)

		expect(getHealth(victim)).toBe(100)
	end)

	it("doesn't let anyone turn fights off to get out of one", function()
		swing(attacker)
		peaceful[victim] = true
		swing(attacker)
		local during = getHealth(victim)
		jest.advanceTimersByTime(30 * 1000)
		swing(attacker)

		expect(during).toBe(100 - 2 * DAMAGE)
		expect(getHealth(victim)).toBe(during)
	end)

	it("shields new arrivals until they hurt someone or time runs out", function()
		CombatServerService:Shield(victim)
		swing(attacker)
		local shielded = getHealth(victim)
		victim.Character.HumanoidRootPart.CFrame *= CFrame.Angles(0, math.pi, 0)
		swing(victim)
		swing(attacker)
		local afterHitting = getHealth(victim)
		CombatServerService:Shield(victim)
		jest.advanceTimersByTime(SHIELD)
		swing(attacker)

		expect(shielded).toBe(100)
		expect(afterHitting).toBe(100 - DAMAGE)
		expect(getHealth(victim)).toBe(100 - 2 * DAMAGE)
	end)

	it("spares someone who was knocked out, until time passes or they hit back", function()
		knockOut(attacker, victim)
		swing(attacker)
		local spared = getHealth(victim)
		jest.advanceTimersByTime(SPARED)
		knockOut(attacker, victim)
		victim.Character.HumanoidRootPart.CFrame *= CFrame.Angles(0, math.pi, 0)
		swing(victim)
		swing(attacker)

		expect(spared).toBe(100)
		expect(getHealth(victim)).toBe(100 - DAMAGE)
		expect(knockouts).toBe(2)
	end)

	it("lets armor take damage until it is used up, and restores it after the fight", function()
		armor = 50
		swing(attacker)
		local first = getHealth(victim)
		swing(attacker)
		local second = getHealth(victim)
		jest.advanceTimersByTime(30 * 1000)
		swing(attacker)

		expect(first).toBe(100)
		expect(second).toBe(100 - (2 * DAMAGE - 50))
		expect(getHealth(victim)).toBe(second)
	end)

	it("aims shots, and nothing else, the way the client says", function()
		local west = Vector3.new(-5, 3, 0)
		victim.Character.HumanoidRootPart.Position = PLACE + Vector3.new(-4, 0, 0)
		CombatServerService:Swing(attacker, west)
		jest.advanceTimersByTime(SECONDS * 1000 + 100)
		local punched = getHealth(victim)
		attack.Beam = Color3.new()
		local aims = { Vector3.new(0 / 0, 0, 0), Vector3.yAxis, "west", west } :: { any }
		for _, aim in aims do
			CombatServerService:Swing(attacker, aim)
			jest.advanceTimersByTime(SECONDS * 1000 + 100)
		end

		expect(punched).toBe(100)
		expect(getHealth(victim)).toBe(100 - DAMAGE)
	end)

	it("doesn't land for someone knocked out in the middle of a swing", function()
		CombatServerService:Swing(attacker)
		attacker.Character.Humanoid.Health = 0
		jest.advanceTimersByTime(500)

		expect(getHealth(victim)).toBe(100)
	end)
end)

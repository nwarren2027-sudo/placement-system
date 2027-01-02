--!strict

const CollectionService = game:GetService("CollectionService")

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const afterEach = JestGlobals.afterEach
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
) :: any

local function createPlayer(distance: number): any
	local character = Instance.new("Model")
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = character
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = Vector3.new(distance, 0, 0)
	root.Parent = character
	return { Character = character, Humanoid = humanoid }
end

local function createTarget(kind: string): Part
	local target = Instance.new("Part")
	target.Position = Vector3.zero
	target:SetAttribute("Interaction", kind)
	CollectionService:AddTag(target, "Interactable")
	target.Parent = Instance.new("Folder")
	return target
end

describe("InteractionServerService", function()
	local useCount = 0

	beforeEach(function()
		jest.useFakeTimers()
		useCount = 0
		local function use()
			useCount += 1
			return "used"
		end
		InteractionServerService:Register("Open", {
			ActionText = "Use",
			ObjectText = "Thing",
			MaxDistance = 10,
			Use = use,
		})
		InteractionServerService:Register("Locked", {
			ActionText = "Use",
			ObjectText = "Thing",
			MaxDistance = 10,
			CanUse = function()
				return false, "staff only"
			end,
			Use = use,
		})
	end)

	afterEach(function()
		jest.useRealTimers()
	end)

	it("lets a nearby player use something", function()
		local wasUsed, message =
			InteractionServerService:TryUse(createPlayer(9), createTarget("Open"))

		expect(wasUsed).toBe(true)
		expect(message).toBe("used")
	end)

	it("refuses a player who is too far away, and says so", function()
		local wasUsed, message =
			InteractionServerService:TryUse(createPlayer(40), createTarget("Open"))

		expect(wasUsed).toBe(false)
		expect(message).never.toBeNil()
		expect(useCount).toBe(0)
	end)

	it("refuses a player without permission, and gives the reason", function()
		local wasUsed, message =
			InteractionServerService:TryUse(createPlayer(1), createTarget("Locked"))

		expect(wasUsed).toBe(false)
		expect(message).toBe("staff only")
		expect(useCount).toBe(0)
	end)

	it("refuses everyone while something is closed, and lets them in again after", function()
		local target = createTarget("Open")
		InteractionServerService:SetClosed(target, "Closed until 7 AM")

		local wasUsed, message = InteractionServerService:TryUse(createPlayer(1), target)
		expect(wasUsed).toBe(false)
		expect(message).toContain("Closed until 7 AM")

		InteractionServerService:SetClosed(target, nil)
		expect((InteractionServerService:TryUse(createPlayer(1), target))).toBe(true)
	end)

	it("refuses a dead player and anything that isn't an interactable", function()
		local dead = createPlayer(1)
		dead.Humanoid.Health = 0
		local untagged = createTarget("Open")
		CollectionService:RemoveTag(untagged, "Interactable")

		InteractionServerService:TryUse(dead, createTarget("Open"))
		InteractionServerService:TryUse(createPlayer(1), untagged)
		InteractionServerService:TryUse(createPlayer(1), createTarget("Unknown"))

		expect(useCount).toBe(0)
	end)

	it("lets only one player take something that is used up", function()
		InteractionServerService:Register("Taken", {
			ActionText = "Take",
			ObjectText = "Thing",
			MaxDistance = 10,
			Use = function(_: any, target: Instance)
				useCount += 1
				target:Destroy()
				return nil
			end,
		})
		local target = createTarget("Taken")

		InteractionServerService:TryUse(createPlayer(1), target)
		InteractionServerService:TryUse(createPlayer(1), target)

		expect(useCount).toBe(1)
	end)

	it("ignores repeated uses until a moment has passed", function()
		local player, target = createPlayer(1), createTarget("Open")
		InteractionServerService:TryUse(player, target)

		InteractionServerService:TryUse(player, target)
		expect(useCount).toBe(1)

		jest.advanceTimersByTime(1000)
		InteractionServerService:TryUse(player, target)
		expect(useCount).toBe(2)
	end)
end)

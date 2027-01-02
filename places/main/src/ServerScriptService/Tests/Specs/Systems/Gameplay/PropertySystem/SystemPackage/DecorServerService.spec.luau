--!strict

const JestGlobals = require("@game/ServerScriptService/Tests/Packages/JestGlobals")
const afterEach = JestGlobals.afterEach
const beforeEach = JestGlobals.beforeEach
const describe = JestGlobals.describe
const expect = JestGlobals.expect
const it = JestGlobals.it
const jest = JestGlobals.jest

const PACKAGE = game.ServerScriptService.Modules.Systems.Gameplay.PropertySystem.SystemPackage
jest.mock(PACKAGE.DecorNetwork, function()
	local remote = { FireClient = function() end }
	return { Changed = remote, Request = remote }
end)
jest.mock(PACKAGE.PropertyNetwork, function()
	return {}
end)

const DecorServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PropertySystem/SystemPackage/DecorServerService"
) :: any

-- Far from anything in the place.
const ORIGIN = CFrame.new(0, 9000, 0)
const SIZES = {
	Table = { Vector3.new(4, 3, 4), "Floor" },
	Rug = { Vector3.new(6, 0.1, 6), "Rug" },
	Art = { Vector3.new(4, 3, 0.3), "Wall" },
	Lamp = { Vector3.new(1, 2, 1), "Surface" },
} :: { [string]: { any } }
const MIDDLE = Vector3.new(0, 0, 0)

local player: any
local money = 0
local stock = {} :: { [string]: number }
local deed: any
local home: any
local built = {} :: { Model }

local function createItem(kind: string): Model
	local size, mount = SIZES[kind][1], SIZES[kind][2]
	local model = Instance.new("Model")
	local part = Instance.new("Part")
	part.Anchored = true
	part.Size = size
	part.CFrame = CFrame.new(0, size.Y / 2, 0)
	part.Parent = model
	model.WorldPivot = CFrame.identity
	model:SetAttribute("Furniture", kind)
	model:SetAttribute("Mount", mount)
	return model
end

-- A 30 by 30 room with a wall at the back, a pillar, and its way in at the front.
local function buildHome(): Model
	local model = Instance.new("Model")
	for _, spec in
		{
			{ Vector3.new(30, 1, 30), Vector3.new(0, -0.5, 0), "Floor" },
			{ Vector3.new(30, 12, 1), Vector3.new(0, 6, 15.5), "Wall" },
			{ Vector3.new(2, 12, 2), Vector3.new(-10, 6, 0), "" },
		} :: { { any } }
	do
		local part = Instance.new("Part")
		part.Anchored = true
		part.Size = spec[1]
		part.CFrame = CFrame.new(spec[2])
		part:SetAttribute("Surface", spec[3])
		part.Parent = model
	end
	model.WorldPivot = CFrame.identity
	model:SetAttribute("Entrance", CFrame.new(0, 3, -12))
	model:PivotTo(ORIGIN)
	DecorServerService:Furnish(model, deed)
	model.Parent = workspace
	table.insert(built, model)
	return model
end

local function getPieces(model: Model): { [string]: Vector3 }
	local pieces = {}
	for _, child in model:GetChildren() do
		if child:GetAttribute("PieceId") then
			pieces[child:GetAttribute("Furniture") :: string] =
				ORIGIN:PointToObjectSpace((child :: Model):GetPivot().Position)
		end
	end
	return pieces
end

local function place(kind: string, position: Vector3, turn: number?): boolean
	return (DecorServerService:Place(player, kind, position, turn or 0))
end

describe("DecorServerService", function()
	beforeEach(function()
		player = {}
		money, stock, deed = 1000, {}, { AcquiredAt = 1 }
		DecorServerService:Configure({
			Items = {
				Table = { Name = "Table", Price = 100 },
				Rug = { Name = "Rug", Price = 10 },
				Art = { Name = "Art", Price = 10 },
				Lamp = { Name = "Lamp", Price = 10 },
			},
			Styles = {
				Walls = { Mint = { Name = "Mint", Price = 50 } },
				Lights = { Pink = { Name = "Pink", Price = 0, Upgrade = "Smart" } },
			},
			Upgrades = { Smart = { Name = "Smart lights", Prices = { 200 } } },
			GetHome = function(): (any, any)
				return home, deed
			end,
			GetStock = function()
				return stock
			end,
			GetLimit = function()
				return 3
			end,
			CreateItem = createItem,
			GetArea = function()
				return ""
			end,
			ApplyStyle = function(model, _, _, style)
				model:SetAttribute("Style", style.Name)
			end,
			Purchase = function(_, price, _, deliver): (boolean, string?)
				if money < price or not deliver() then
					return false, "No"
				end
				money -= price
				return true, nil
			end,
			Notify = function() end,
			OnChanged = function() end,
		})
		home = { Id = "Cottage", Model = buildHome() }
	end)

	afterEach(function()
		for _, model in built do
			model:Destroy()
		end
		built = {}
	end)

	it("sells furniture, and puts it back in the same spot next time", function()
		expect(place("Table", Vector3.new(5, 0, 2), 90)).toBe(true)

		expect(money).toBe(900)
		home.Model:Destroy()
		expect(getPieces(buildHome())).toEqual({ Table = Vector3.new(5, 0, 2) })
	end)

	it("changes nothing for someone who isn't in a home of their own", function()
		place("Table", MIDDLE)
		local model = home.Model
		home = nil

		place("Rug", MIDDLE)
		DecorServerService:Move(player, "1", Vector3.new(5, 0, 5), 0)
		DecorServerService:PutAway(player, "1")
		DecorServerService:SetStyle(player, "Walls", "Mint")
		DecorServerService:BuyUpgrade(player, "Smart")

		expect(money).toBe(900)
		expect(getPieces(model)).toEqual({ Table = Vector3.zero })
		expect(model:GetAttribute("Style")).toBeNil()
	end)

	it("refuses spots that are outside, taken, or in the way", function()
		place("Table", MIDDLE)
		local accepted = {}
		for name, spot in
			{
				outside = Vector3.new(40, 0, 0),
				overTheEdge = Vector3.new(14.5, 0, 0),
				inTheAir = Vector3.new(6, 4, 6),
				onAnother = Vector3.new(2, 0, 0),
				inAPillar = Vector3.new(-9, 0, 0),
				inTheWall = Vector3.new(6, 0, 14.5),
				atTheDoor = Vector3.new(3, 0, -12),
			}
		do
			if place("Table", spot :: Vector3) then
				table.insert(accepted, name)
			end
		end

		expect(accepted).toEqual({})
		expect(money).toBe(900)
	end)

	it("gives each kind of furniture the support it needs", function()
		place("Table", MIDDLE)

		expect(place("Art", Vector3.new(0, 4, 0))).toBe(false)
		expect(place("Lamp", Vector3.new(0, 6, 0))).toBe(false)
		expect(place("Rug", MIDDLE)).toBe(true)
		expect(place("Lamp", Vector3.new(0, 3, 0))).toBe(true)
		DecorServerService:PutAway(player, "2")
		expect(place("Art", Vector3.new(0, 4, 14.85))).toBe(true)
	end)

	it("keeps what is put away, and places it again for free", function()
		place("Table", MIDDLE)

		DecorServerService:PutAway(player, "1")
		expect(getPieces(home.Model)).toEqual({})
		expect(stock.Table).toBe(1)
		place("Table", MIDDLE)

		expect(money).toBe(900)
		expect(stock.Table).toBeNil()
	end)

	it("moves a piece, but not from under another", function()
		place("Table", MIDDLE)
		DecorServerService:Move(player, "1", Vector3.new(1, 0, 0), 0)
		expect(getPieces(home.Model).Table).toEqual(Vector3.new(1, 0, 0))
		place("Lamp", Vector3.new(1, 3, 0))

		DecorServerService:Move(player, "1", Vector3.new(8, 0, 8), 0)
		DecorServerService:PutAway(player, "1")

		expect(getPieces(home.Model).Table).toEqual(Vector3.new(1, 0, 0))
	end)

	it("holds no more than the home's limit", function()
		place("Table", MIDDLE)
		place("Table", Vector3.new(8, 0, 0))
		place("Table", Vector3.new(0, 0, 8))

		expect(place("Table", Vector3.new(8, 0, 8))).toBe(false)
		expect(money).toBe(700)
	end)

	it("charges for a style once, and only with the upgrade it needs", function()
		DecorServerService:SetStyle(player, "Walls", "Mint")
		DecorServerService:SetStyle(player, "Walls", "Mint")
		expect(money).toBe(950)
		DecorServerService:SetStyle(player, "Lights", "Pink")
		expect(deed.Styles.Lights).toBeNil()

		DecorServerService:BuyUpgrade(player, "Smart")
		DecorServerService:BuyUpgrade(player, "Smart")
		DecorServerService:SetStyle(player, "Lights", "Pink")

		expect(money).toBe(750)
		expect(deed.Styles.Lights).toBe("Pink")
	end)

	it("ignores requests that make no sense", function()
		local nan = 0 / 0
		for _, request in
			{
				{ "Place", "Table", Vector3.new(nan, 0, 0), 0 },
				{ "Place", "Table", Vector3.zero, nan },
				{ "Place", "Table", "here", 0 },
				{ "Place", "Throne", Vector3.zero, 0 },
				{ "Style", "Roof", "Mint" },
			} :: { { any } }
		do
			DecorServerService:HandleRequest(player, table.unpack(request))
		end

		expect(money).toBe(1000)
		expect(deed).toEqual({ AcquiredAt = 1 })
	end)

	it("gives back the furniture of a home that is sold", function()
		place("Table", MIDDLE)
		place("Table", Vector3.new(8, 0, 0))

		DecorServerService:Pack(player, deed)

		expect(stock.Table).toBe(2)
	end)
end)

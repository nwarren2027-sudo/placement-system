--!strict

--[[
	What players do to the inside of their own homes: furniture, colors, and upgrades.
	It is saved in the home's deed, and only its owner can change it, from inside.
]]

const DecorNetwork = require("./DecorNetwork")
const PlacementRules = require("./PlacementRules")
const PropertyServerService = require("./PropertyServerService")
const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")

type Deed = PropertyServerService.Deed
type Home = PropertyServerService.Home
type Piece = PropertyServerService.Piece
export type Item = { Name: string, Price: number, [string]: any }
-- Upgrade is the upgrade that the home needs first.
export type Style = { Name: string, Price: number, Upgrade: string?, [string]: any }
-- One price for each level.
export type Upgrade = { Name: string, Prices: { number }, [string]: any }
export type Config = {
	Items: { [string]: Item? },
	-- By what they change, such as "Walls".
	Styles: { [string]: { [string]: Style? }? },
	Upgrades: { [string]: Upgrade? },
	-- The home the player is in, if it is theirs, and its deed.
	GetHome: (player: Player) -> (Home?, Deed?),
	-- How many of each item the player has put away, or nil while that can't be changed.
	GetStock: (player: Player) -> { [string]: number? }?,
	GetLimit: (propertyId: string) -> number,
	CreateItem: (kind: string) -> Model?,
	-- The part of the home that a style is for: the room the player is in, or all of it ("").
	GetArea: (player: Player, home: Model, surface: string) -> string?,
	ApplyStyle: (home: Model, surface: string, area: string, style: Style) -> (),
	Purchase: (
		player: Player,
		price: number,
		text: string,
		deliver: () -> (boolean, string?)
	) -> (boolean, string?),
	Notify: (player: Player, message: string) -> (),
	OnChanged: (player: Player) -> (),
}

-- No home is this wide, from its middle.
const MAX_REACH = 200

local Module = {}

local config = nil :: Config?
local limiter = RateLimiter.new(10)

local function getConfig(): Config
	if not config then
		error("DecorServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
end

local function getPieces(home: Model): { [string]: Model? }
	local pieces = {} :: { [string]: Model? }
	for _, child in home:GetChildren() do
		local id = child:GetAttribute("PieceId")
		if typeof(id) == "string" and child:IsA("Model") then
			pieces[id] = child
		end
	end
	return pieces
end

local function toPiece(kind: string, home: Model, frame: CFrame): Piece
	local own = home:GetPivot():ToObjectSpace(frame)
	local _, turn = own:ToOrientation()
	local function round(value: number): number
		return math.round(value * 100) / 100
	end
	return {
		Kind = kind,
		X = round(own.X),
		Y = round(own.Y),
		Z = round(own.Z),
		Turn = math.round(math.deg(turn)) % 360,
	}
end

local function toFrame(home: Model, position: Vector3, turn: number): CFrame
	return home:GetPivot() * CFrame.new(position) * CFrame.Angles(0, math.rad(turn), 0)
end

local function addPiece(home: Model, id: string, piece: Piece): Model?
	local model = getConfig().CreateItem(piece.Kind)
	if not model then
		return nil
	end
	model:SetAttribute("PieceId", id)
	model:PivotTo(toFrame(home, Vector3.new(piece.X, piece.Y, piece.Z), piece.Turn))
	model.Parent = home
	return model
end

--[[
	Makes a new copy of a home look the way its owner left it. A home nobody has changed
	keeps the furniture it came with.
]]
function Module:Furnish(home: Model, deed: Deed)
	local nextId = 0
	for _, child in home:GetChildren() do
		if not child:GetAttribute("Furniture") then
			continue
		end
		if deed.Furniture then
			child:Destroy()
		else
			nextId += 1
			child:SetAttribute("PieceId", tostring(nextId))
		end
	end
	for id, piece in deed.Furniture or {} :: { [string]: Piece } do
		addPiece(home, id, piece)
	end
	for key, styleId in deed.Styles or {} :: { [string]: string } do
		local surface, area = string.match(key, "^(%a+)/?(.*)$")
		local styles = surface and getConfig().Styles[surface]
		local style = styles and styles[styleId]
		if surface and area and style then
			getConfig().ApplyStyle(home, surface, area, style)
		end
	end
end

-- The saved furniture, starting from what the home came with.
local function getLayout(home: Model, deed: Deed): { [string]: Piece }
	if deed.Furniture then
		return deed.Furniture
	end
	local layout = {}
	for id, model in getPieces(home) :: { [string]: Model } do
		local kind = model:GetAttribute("Furniture") :: string
		layout[id] = toPiece(kind, home, model:GetPivot())
	end
	return layout
end

local function count(map: { [string]: any }): number
	local total = 0
	for _ in map do
		total += 1
	end
	return total
end

-- Tells the player about the home they are in, or that they aren't in one of theirs.
function Module:Refresh(player: Player)
	local settings = getConfig()
	local home, deed = settings.GetHome(player)
	if not home or not deed then
		DecorNetwork.Changed:FireClient(player, nil)
		return
	end
	DecorNetwork.Changed:FireClient(player, {
		Id = home.Id,
		Count = count(deed.Furniture or getPieces(home.Model)),
		Limit = settings.GetLimit(home.Id),
		Stock = settings.GetStock(player) or {},
		Styles = deed.Styles or {},
		Upgrades = deed.Upgrades or {},
	})
end

local function commit(player: Player)
	getConfig().OnChanged(player)
	Module:Refresh(player)
end

--[[
	Puts an item in the player's home, from the ones they have put away or else a new
	one that they pay for. position and turn (in degrees) are from the home's middle.
]]
function Module:Place(
	player: Player,
	kind: string,
	position: Vector3,
	turn: number
): (boolean, string?)
	local settings = getConfig()
	local home, deed = settings.GetHome(player)
	local stock, item = settings.GetStock(player), settings.Items[kind]
	if not home or not deed or not stock or not item then
		return false, nil
	end
	local layout = getLayout(home.Model, deed)
	if count(layout) >= settings.GetLimit(home.Id) then
		return false, "This home is full. Put something away first."
	end
	local model = settings.CreateItem(kind)
	if not model then
		return false, nil
	end
	local frame, problem = PlacementRules.resolve(
		home.Model,
		PlacementRules.getMount(model) or "Floor",
		PlacementRules.getShape(model),
		toFrame(home.Model, position, turn)
	)
	model:Destroy()
	if not frame then
		return false, problem
	end
	local function deliver(): (boolean, string?)
		local id = 1
		while layout[tostring(id)] do
			id += 1
		end
		layout[tostring(id)] = toPiece(kind, home.Model, frame)
		deed.Furniture = layout
		addPiece(home.Model, tostring(id), layout[tostring(id)])
		return true, nil
	end
	local stored = stock[kind] or 0
	if stored > 0 then
		stock[kind] = if stored > 1 then stored - 1 else nil
		deliver()
	else
		local wasBought, refusal = settings.Purchase(player, item.Price, item.Name, deliver)
		if not wasBought then
			return false, refusal
		end
	end
	commit(player)
	return true, nil
end

-- The player's home, its furniture, and this piece of it, when they may change it.
local function findOwnPiece(
	player: Player,
	id: string
): (Home?, Deed?, { [string]: Piece }?, Model?)
	local home, deed = getConfig().GetHome(player)
	if not home or not deed then
		return nil, nil, nil, nil
	end
	local layout, model = getLayout(home.Model, deed), getPieces(home.Model)[id]
	if not layout[id] or not model then
		return nil, nil, nil, nil
	end
	return home, deed, layout, model
end

const HOLDS_SOMETHING = "Take what's on it off first."

function Module:Move(
	player: Player,
	id: string,
	position: Vector3,
	turn: number
): (boolean, string?)
	local home, deed, layout, model = findOwnPiece(player, id)
	if not home or not deed or not layout or not model then
		return false, nil
	end
	if PlacementRules.isHoldingUp(home.Model, model) then
		return false, HOLDS_SOMETHING
	end
	local frame, problem = PlacementRules.resolve(
		home.Model,
		PlacementRules.getMount(model) or "Floor",
		PlacementRules.getShape(model),
		toFrame(home.Model, position, turn),
		model
	)
	if not frame then
		return false, problem
	end
	layout[id] = toPiece(layout[id].Kind, home.Model, frame)
	deed.Furniture = layout
	model:PivotTo(frame)
	commit(player)
	return true, nil
end

-- Takes a piece out of the home. The player keeps it, for any home of theirs.
function Module:PutAway(player: Player, id: string): (boolean, string?)
	local home, deed, layout, model = findOwnPiece(player, id)
	local stock = getConfig().GetStock(player)
	if not home or not deed or not layout or not model or not stock then
		return false, nil
	end
	if PlacementRules.isHoldingUp(home.Model, model) then
		return false, HOLDS_SOMETHING
	end
	local kind = layout[id].Kind
	stock[kind] = (stock[kind] or 0) + 1
	layout[id] = nil
	deed.Furniture = layout
	model:Destroy()
	commit(player)
	return true, nil
end

-- Changes the color or material of the walls, the lights, or the floor of one room.
function Module:SetStyle(player: Player, surface: string, styleId: string): (boolean, string?)
	local settings = getConfig()
	local home, deed = settings.GetHome(player)
	local styles = settings.Styles[surface]
	local style = styles and styles[styleId]
	local area = home and settings.GetArea(player, home.Model, surface)
	if not home or not deed or not style or not area then
		return false, nil
	end
	local upgrades: { [string]: number } = deed.Upgrades or {}
	if style.Upgrade and not upgrades[style.Upgrade] then
		local upgrade = settings.Upgrades[style.Upgrade] :: Upgrade
		return false, `This needs {upgrade.Name}.`
	end
	local key = if area == "" then surface else `{surface}/{area}`
	local saved: { [string]: string } = deed.Styles or {}
	if saved[key] == styleId then
		return false, nil
	end
	local wasBought, problem = settings.Purchase(player, style.Price, style.Name, function()
		saved[key] = styleId
		deed.Styles = saved
		settings.ApplyStyle(home.Model, surface, area, style)
		return true, nil
	end)
	if not wasBought then
		return false, problem
	end
	commit(player)
	return true, nil
end

-- Buys the next level of an upgrade.
function Module:BuyUpgrade(player: Player, upgradeId: string): (boolean, string?)
	local settings = getConfig()
	local home, deed = settings.GetHome(player)
	local upgrade = settings.Upgrades[upgradeId]
	if not home or not deed or not upgrade then
		return false, nil
	end
	local levels: { [string]: number } = deed.Upgrades or {}
	local level = (levels[upgradeId] or 0) + 1
	local price = upgrade.Prices[level]
	if not price then
		return false, nil
	end
	local wasBought, problem = settings.Purchase(player, price, upgrade.Name, function()
		levels[upgradeId] = level
		deed.Upgrades = levels
		return true, nil
	end)
	if not wasBought then
		return false, problem
	end
	commit(player)
	return true, `{upgrade.Name} added.`
end

-- Puts away everything in a home that is being sold.
function Module:Pack(player: Player, deed: Deed)
	local stock = getConfig().GetStock(player)
	if not stock then
		return
	end
	for _, piece in deed.Furniture or {} :: { [string]: Piece } do
		stock[piece.Kind] = (stock[piece.Kind] or 0) + 1
	end
end

local function isSpot(position: unknown, turn: unknown): boolean
	-- Comparing this way round also turns away NaN.
	return typeof(position) == "Vector3"
		and position.Magnitude < MAX_REACH
		and typeof(turn) == "number"
		and math.abs(turn) <= 360
end

--[[
	Handles one request from a client. Nothing in it is trusted.
]]
function Module:HandleRequest(
	player: Player,
	action: unknown,
	id: unknown,
	detail: unknown,
	turn: unknown
)
	if not limiter:Allow(player) or typeof(id) ~= "string" then
		return
	end
	local _, message = false, nil :: string?
	if action == "PutAway" then
		_, message = Module:PutAway(player, id)
	elseif action == "Upgrade" then
		_, message = Module:BuyUpgrade(player, id)
	elseif action == "Style" and typeof(detail) == "string" then
		_, message = Module:SetStyle(player, id, detail)
	elseif action == "Place" and isSpot(detail, turn) then
		_, message = Module:Place(player, id, detail :: Vector3, turn :: number)
	elseif action == "Move" and isSpot(detail, turn) then
		_, message = Module:Move(player, id, detail :: Vector3, turn :: number)
	end
	if message then
		getConfig().Notify(player, message)
	end
end

function Module:Start()
	DecorNetwork.Request.OnServerEvent:Connect(function(player, action, id, detail, turn)
		Module:HandleRequest(player, action, id, detail, turn)
	end)
end

return Module

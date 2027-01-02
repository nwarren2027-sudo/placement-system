--!strict

const CollectionService = game:GetService("CollectionService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")

const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const DecorCatalog = require("./DecorCatalog")
const DecorServerService = require("../SystemPackage/DecorServerService")
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const PropertyCatalog = require("./PropertyCatalog")
const PropertyServerService = require("../SystemPackage/PropertyServerService")

-- Pure colored light turns everything of another color black.
const LIGHT_WHITENESS = 0.5

local Module = {}

local function createItem(kind: string): Model?
	local folder = ReplicatedStorage:FindFirstChild("Furniture")
	local source = folder and folder:FindFirstChild(kind)
	if not source then
		warn(`[Decor] No model for {kind}. Run MapTools.WorldHomes.`)
		return nil
	end
	local model = source:Clone() :: Model
	if model:GetAttribute("Interaction") then
		CollectionService:AddTag(model, "Interactable")
	end
	return model
end

-- The room the player is in.
local function findRoom(player: Player, home: Model): string?
	local character = player.Character
	if not character then
		return nil
	end
	local position = character:GetPivot().Position
	local best, bestArea = nil, math.huge
	for _, zone in home:GetChildren() do
		if zone.Name ~= "RoomZone" or not zone:IsA("BasePart") then
			continue
		end
		local offset = zone.CFrame:PointToObjectSpace(position)
		local isInside = math.abs(offset.X) <= zone.Size.X / 2
			and math.abs(offset.Z) <= zone.Size.Z / 2
		local area = zone.Size.X * zone.Size.Z
		if isInside and area < bestArea then
			best, bestArea = zone:GetAttribute("Floor") :: string?, area
		end
	end
	return best
end

local function applyStyle(home: Model, surface: string, area: string, style: any)
	for _, part in home:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		local kind = part:GetAttribute("Surface")
		if surface == "Walls" and kind == "Wall" then
			part.Color = style.Color
		elseif surface == "Floors" and part:GetAttribute("Floor") == area and kind == "Floor" then
			part.Color = style.Color
			part.Material = style.Material
		elseif surface == "Lights" and kind == "Light" then
			part.Color = style.Color
			for _, light in part:GetChildren() do
				if light:IsA("Light") then
					light.Color = style.Color:Lerp(Color3.new(1, 1, 1), LIGHT_WHITENESS)
				end
			end
		end
	end
end

function Module:Init()
	DecorServerService:Configure({
		Items = DecorCatalog.Items :: any,
		Styles = DecorCatalog.Styles :: any,
		Upgrades = DecorCatalog.Upgrades :: any,
		GetHome = function(player)
			return PropertyServerService:GetOwnHome(player)
		end,
		GetStock = function(player)
			local data = DataServerService:GetData(player)
			return data and data.Properties.Furniture
		end,
		GetLimit = function(propertyId)
			local property = PropertyCatalog.Properties[propertyId]
			return if property then DecorCatalog.Limits[property.Kind] else 0
		end,
		CreateItem = createItem,
		GetArea = function(player, home, surface)
			return if surface == "Floors" then findRoom(player, home) else ""
		end,
		ApplyStyle = applyStyle,
		Purchase = function(player, price, text, deliver)
			if price == 0 then
				return deliver()
			end
			return CurrencyServerService:Purchase(player, price, text, deliver)
		end,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		OnChanged = function(player)
			PropertyServerService:Commit(player)
		end,
	})
end

return Module

--!strict

const CollectionService = game:GetService("CollectionService")
const ServerStorage = game:GetService("ServerStorage")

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

-- Straight above the building, so the player's place on the map stays right, and far enough
-- that the city streams out.
const HOME_HEIGHT, HOME_SPACING = 5000, 120
const FADE_SECONDS = 0.3
const STREAM_SECONDS = 6

local Module = {}

local levels = {} :: { [number]: Model? }

local function createHome(
	owner: Player,
	propertyId: string,
	deed: PropertyServerService.Deed,
	door: Vector3
): (Model?, CFrame?)
	local property = PropertyCatalog.Properties[propertyId]
	local interiors = ServerStorage:FindFirstChild("HomeInteriors")
	local source = property and interiors and interiors:FindFirstChild(property.Kind)
	local entrance = source and source:GetAttribute("Entrance")
	if not source or typeof(entrance) ~= "CFrame" then
		warn(`[Property] No interior for {propertyId}. Run MapTools.WorldHomes.`)
		return nil, nil
	end
	local level = 1
	while levels[level] do
		level += 1
	end
	local model = source:Clone() :: Model
	local frame = CFrame.new(door.X, HOME_HEIGHT + level * HOME_SPACING, door.Z)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:PivotTo(frame)
	model:SetAttribute("HomeOwner", owner.UserId)
	model:SetAttribute("Property", propertyId)
	DecorServerService:Furnish(model, deed)
	model.Parent = workspace
	-- The originals have no tag, or they would get prompts of their own.
	for _, item in model:GetDescendants() do
		if item:GetAttribute("Interaction") then
			CollectionService:AddTag(item, "Interactable")
		end
	end
	levels[level] = model
	return model, frame * entrance
end

local function moveAsync(player: Player, frame: CFrame)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not character or not humanoid or not root then
		return
	end
	humanoid.Sit = false
	-- The client covers the screen while this is set.
	player:SetAttribute("IsMovingHome", true)
	task.wait(FADE_SECONDS)
	-- Held still until the floor there has reached the client.
	root.Anchored = true
	character:PivotTo(frame)
	-- Fails when the player leaves partway.
	pcall(function()
		player:RequestStreamAroundAsync(frame.Position, STREAM_SECONDS)
	end)
	task.wait(FADE_SECONDS)
	root.Anchored = false
	-- The client turns the camera once this clears, so it must know where it is by then.
	task.wait(FADE_SECONDS)
	player:SetAttribute("IsMovingHome", nil)
end

local function getOwned(player: Player): any
	local data = DataServerService:GetData(player)
	return data and data.Properties.Owned
end

-- The inventory reads this, on both sides.
local function updateStorage(player: Player)
	local slots = 0
	for propertyId, deed in getOwned(player) or {} do
		local property = PropertyCatalog.Properties[propertyId]
		slots += if property then PropertyCatalog.Storage[property.Kind] else 0
		slots += (deed.Upgrades and deed.Upgrades.Storage or 0) * DecorCatalog.StorageStep
	end
	player:SetAttribute("ExtraStorage", slots)
end

local function onStayChanged(player: Player, home: PropertyServerService.Home?)
	DecorServerService:Refresh(player)
	local deed = home and home.Owner ~= player and getOwned(home.Owner)[home.Id]
	if home and deed and deed.Upgrades and deed.Upgrades.Alarm then
		InteractionServerService:Notify(
			home.Owner,
			`🔔 {player.DisplayName} came into {(PropertyCatalog.Properties[home.Id] :: any).Name}.`
		)
	end
end

function Module:Init()
	PropertyServerService:Configure({
		Properties = PropertyCatalog.Properties :: any,
		SaleShare = PropertyCatalog.SaleShare,
		GetOwned = getOwned,
		Purchase = function(player, property, deliver)
			return CurrencyServerService:Purchase(player, property.Price, property.Name, deliver)
		end,
		Refund = function(player, property, amount)
			return CurrencyServerService:Grant(player, amount, `Sold {property.Name}`)
		end,
		CreateHome = createHome,
		RemoveHome = function(model)
			for level, other in levels do
				if other == model then
					levels[level] = nil
				end
			end
			model:Destroy()
		end,
		MoveAsync = moveAsync,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		OnStayChanged = onStayChanged,
		OnSold = function(player, deed)
			DecorServerService:Pack(player, deed)
		end,
		OnChanged = function(player)
			updateStorage(player)
			DataServerService:SaveSoon(player)
		end,
	})
	DataServerService:ObserveLoaded(function(player)
		updateStorage(player)
		PropertyServerService:Refresh(player)
	end)
	InteractionServerService:Register("Home", {
		ActionText = "See this home",
		ObjectText = "Front door",
		MaxDistance = 9,
		Use = function(player, target)
			local propertyId = target:GetAttribute("Property")
			if typeof(propertyId) == "string" then
				PropertyServerService:OpenDoor(player, propertyId, target:GetPivot().Position)
			end
			return nil
		end,
	})
	InteractionServerService:Register("HomeExit", {
		ActionText = "Go outside",
		ObjectText = "Front door",
		MaxDistance = 9,
		Use = function(player)
			PropertyServerService:Leave(player)
			return nil
		end,
	})
end

return Module

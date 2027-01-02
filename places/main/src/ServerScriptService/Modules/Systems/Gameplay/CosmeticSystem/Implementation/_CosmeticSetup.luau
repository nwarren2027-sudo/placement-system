--!strict

const CollectionService = game:GetService("CollectionService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const ServerScriptService = game:GetService("ServerScriptService")

const CosmeticCatalog = require("./CosmeticCatalog")
const CosmeticServerService = require("../SystemPackage/CosmeticServerService")
const CosmeticTypes = require("../SystemPackage/CosmeticTypes")
const CustodyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PrisonSystem/SystemPackage/CustodyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const ItemModels = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemModels"
)
const Outfitter = require("./Outfitter")
const ShopCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Economy/ShopSystem/Implementation/ShopCatalog"
)
const ShopSale =
	require("@game/ServerScriptService/Modules/Systems/Economy/ShopSystem/Implementation/ShopSale")

-- The avatar before any of the city's clothes, kept inside the character for its owner's
-- preview as well.
const OWN_LOOK = "OwnAvatar"
const RACKS = { ClothesRack = true, Mannequin = true } :: { [string]: boolean? }

local Module = {}

-- The looks that characters are being dressed in, and the last one asked for meanwhile.
local dressing = {} :: { [Model]: CosmeticTypes.Look? }

local function dressAsync(player: Player, look: CosmeticTypes.Look)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		not character
		or not humanoid
		or not player:HasAppearanceLoaded()
		-- Prisoners wear the jumpsuit. They are dressed again when they get out.
		or CustodyServerService:IsHeld(player)
	then
		return
	end
	local isBusy = dressing[character] ~= nil
	dressing[character] = look
	if isBusy then
		return
	end
	local own = (
		character:FindFirstChild(OWN_LOOK) or humanoid:GetAppliedDescription()
	) :: HumanoidDescription
	own.Name = OWN_LOOK
	own.Parent = character
	local wanted: CosmeticTypes.Look
	repeat
		wanted = dressing[character] :: CosmeticTypes.Look
		-- Fails when Roblox's servers don't answer, or the character is gone by then.
		local isDone, problem = pcall(function()
			humanoid:ApplyDescriptionAsync(Outfitter.compose(own, wanted))
		end)
		if isDone then
			Outfitter.finish(character, wanted)
		elseif character.Parent then
			warn(`[Cosmetics] {player.Name} couldn't be dressed: {problem}`)
		end
	until dressing[character] == wanted
	dressing[character] = nil
end

local function getPrices(store: string): { [string]: number }
	local prices = {}
	for id, cosmetic in CosmeticCatalog.Cosmetics :: { [string]: CosmeticCatalog.Cosmetic } do
		if cosmetic.Store == store then
			prices[id] = cosmetic.Price
		end
	end
	return prices
end

local function sell(player: Player, store: string, id: string, give: () -> ()): (boolean, string?)
	local cosmetic = CosmeticCatalog.Cosmetics[id]
	local offer = ShopSale.getOffer(store, getPrices(store))
	local goods = offer.Goods[id]
	local data = DataServerService:GetData(player)
	if not cosmetic or not goods or not data then
		return false, nil
	end
	return ShopSale.sell(player, store, {
		Name = cosmetic.Name,
		UsualPrice = cosmetic.Price,
		Price = goods.Price,
		Amount = 1,
		SellerId = offer.SellerId,
		Give = function()
			give()
			return true, nil
		end,
		TakeBack = function()
			data.Cosmetics.Owned[id] = nil
		end,
	})
end

-- For the hats that are models of the city. Players get them from here.
local function createProps()
	local folder = Instance.new("Folder")
	folder.Name = "CosmeticProps"
	local mapTools = ServerScriptService:FindFirstChild("MapTools")
	local props = mapTools and mapTools:FindFirstChild("Props")
	for id, cosmetic in CosmeticCatalog.Cosmetics :: { [string]: CosmeticCatalog.Cosmetic } do
		local prop = cosmetic.Prop
		if not prop then
			continue
		end
		local source = if prop.Item
			then ItemModels.create(prop.Item)
			else props and props:FindFirstChild(prop.Model :: string)
		if not source then
			continue
		end
		local model = Instance.new("Model")
		model.Name = id
		local copy = source:Clone()
		copy.Parent = model
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored, part.Massless = false, true
				part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
			end
		end
		local size = model:GetExtentsSize()
		model:ScaleTo(prop.Size / math.max(size.X, size.Y, size.Z))
		-- It stands on the head by its base.
		local frame, scaled = model:GetBoundingBox()
		model.WorldPivot = CFrame.new(frame.Position - Vector3.yAxis * scaled.Y / 2)
			* (prop.Offset or CFrame.identity):Inverse()
		model.Parent = folder
	end
	folder.Parent = ReplicatedStorage
end

local function addInteraction(target: Instance, kind: string, store: string)
	target:SetAttribute("Interaction", kind)
	target:SetAttribute("Store", store)
	target:SetAttribute("ObjectText", store)
	CollectionService:AddTag(target, "Interactable")
end

-- Racks and mannequins sell clothes, and so does the checkout where nothing else is sold.
-- Every chair in a barber shop is for haircuts.
local function findStores()
	local city = workspace:FindFirstChild("SolmareBay")
	local districts = city and city:FindFirstChild("Districts")
	if not districts then
		return
	end
	for _, building in districts:QueryDescendants("Model") do
		if table.find(CosmeticCatalog.ClothingStores, building.Name) then
			for _, thing in building:GetDescendants() do
				local isCheckout = thing:GetAttribute("Interaction") == "Register"
					and not ShopCatalog.Shops[building.Name]
				if isCheckout or RACKS[thing.Name] and thing:IsA("Model") then
					addInteraction(thing, "ClothesRack", building.Name)
				end
			end
		elseif building:FindFirstChild("BarberPole") then
			for _, chair in building:GetChildren() do
				if chair.Name == "ArmChair" then
					addInteraction(chair, "BarberChair", CosmeticCatalog.BarberStore)
				end
			end
		end
	end
end

function Module:Init()
	createProps()
	findStores()
	CosmeticServerService:Configure({
		GetRecord = function(player)
			local data = DataServerService:GetData(player)
			return data and data.Cosmetics
		end,
		GetSlot = function(id)
			local cosmetic = CosmeticCatalog.Cosmetics[id]
			return cosmetic and cosmetic.Slot
		end,
		GetOffer = function(store)
			return ShopSale.getOffer(store, getPrices(store))
		end,
		Sell = sell,
		GetObstacle = function(player)
			return if CustodyServerService:IsHeld(player)
				then "You can change clothes when you get out."
				else nil
		end,
		OnChanged = function(player, look)
			task.spawn(dressAsync, player, table.clone(look))
		end,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		Save = function(player)
			DataServerService:SaveSoon(player)
		end,
	})
	local function use(player: Player, target: PVInstance): string?
		local store = target:GetAttribute("Store") :: string
		CosmeticServerService:Open(player, store, target:GetPivot().Position)
		return nil
	end
	InteractionServerService:Register("ClothesRack", {
		ActionText = "Browse clothes",
		ObjectText = "Clothing store",
		MaxDistance = 8,
		Use = use,
	})
	InteractionServerService:Register("BarberChair", {
		ActionText = "Get a haircut",
		ObjectText = CosmeticCatalog.BarberStore,
		MaxDistance = 7,
		Use = use,
	})
	DataServerService:ObserveLoaded(function(player)
		player.CharacterAppearanceLoaded:Connect(function()
			CosmeticServerService:Refresh(player)
		end)
		CosmeticServerService:Refresh(player)
	end)
end

return Module

--!strict

const Players = game:GetService("Players")
const RunService = game:GetService("RunService")
const TextService = game:GetService("TextService")

const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const GangCatalog = require("./GangCatalog")
const GangProgress = require("../SystemPackage/GangProgress")
const GangRules = require("../SystemPackage/GangRules")
const GangServerService = require("../SystemPackage/GangServerService")
const GangStore = require("../SystemPackage/GangStore")
const GarageServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/GarageSystem/SystemPackage/GarageServerService"
)
const Headquarters = require("./Headquarters")
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const InventoryServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/SystemPackage/InventoryServerService"
)
const ItemCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/Implementation/ItemCatalog"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const TAG_NAME = "GangTag"
const TAG_DISTANCE = 60
-- On the player: the gang they are in, for other systems and every client.
const GANG_ATTRIBUTE = "GangId"
-- The page with buildings shows its Buy button this close to one.
const DOOR_PAGE_DISTANCE = 20
const NO_GANG = "Start or join a gang first. Open Gang on your phone."
const OUTSIDER = "Only the gang's members can use this."

local Module = {}

-- Shows the gang over the player's head, for everyone else.
local function updateTag(player: Player, gang: GangRules.Gang?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local old = root:FindFirstChild(TAG_NAME)
	if old then
		old:Destroy()
	end
	if not gang then
		return
	end
	local tag = Panel.create("BillboardGui", {
		Name = TAG_NAME,
		Size = UDim2.fromOffset(200, 22),
		StudsOffsetWorldSpace = Vector3.new(0, 4.4, 0),
		MaxDistance = TAG_DISTANCE,
		PlayerToHideFrom = player,
	}, root)
	Panel.createLabel({
		Text = `{gang.Emblem} {gang.Name}  Lv {GangProgress.getLevel(gang)}`,
		Size = UDim2.fromScale(1, 1),
		TextColor3 = GangCatalog.getColor(gang.Color),
		TextStrokeTransparency = 0.3,
		Font = Panel.BoldFont,
	}, tag)
end

local function takeItems(player: Player, items: { [string]: number }): (boolean, string?)
	for id, amount in items do
		if InventoryServerService:GetCount(player, id) < amount then
			return false, "You don't have all of that anymore."
		end
	end
	for id, amount in items do
		InventoryServerService:Remove(player, id, amount)
	end
	return true, nil
end

local function giveItems(player: Player, items: { [string]: number }): boolean
	local given = {}
	for id, amount in items do
		if not InventoryServerService:Add(player, id, amount) then
			takeItems(player, given)
			return false
		end
		given[id] = amount
	end
	return true
end

-- The gang of a player who stands in its headquarters, if their rank may use the stash.
local function getStashGang(player: Player): (GangRules.Gang?, string?)
	local gang = GangServerService:GetGang(player)
	if not gang or not Headquarters.isInside(player, gang) then
		return nil, OUTSIDER
	elseif not GangRules.isAllowed(gang, player.UserId, "UseStash") then
		return nil,
			`Only the rank of {GangRules.getNeededRank(gang, "UseStash")} and up can use the stash.`
	end
	return gang, nil
end

local function useDoor(player: Player, target: Instance): string?
	local gang, id = GangServerService:GetGang(player), Headquarters.getId(target)
	if not gang then
		return NO_GANG
	elseif gang.Headquarters == id then
		Headquarters.enter(player, gang)
	elseif gang.Headquarters then
		local own = GangCatalog.getHeadquarters(gang.Headquarters)
		return `Your gang's headquarters is {own and own.Name}.`
	else
		local position = (target :: BasePart).Position
		GangServerService:OpenPage(player, "Headquarters", position, DOOR_PAGE_DISTANCE)
	end
	return nil
end

local function useGarage(player: Player, target: Instance): string?
	local gang = GangServerService:GetGang(player)
	if not gang or gang.Headquarters ~= Headquarters.getId(target) then
		return OUTSIDER
	elseif GangRules.getLevel(gang, "Garage") == 0 then
		return "Your gang needs the Garage upgrade to bring cars here."
	end
	GarageServerService:OpenGarage(player, "Garage", (target :: BasePart).Position)
	return nil
end

local function registerInteractions()
	local function register(
		kind: string,
		actionText: string,
		use: (player: Player, target: PVInstance) -> string?
	)
		InteractionServerService:Register(kind, {
			ActionText = actionText,
			ObjectText = "Gang headquarters",
			MaxDistance = 9,
			Use = use,
		})
	end
	register("GangDoor", "Go in", useDoor)
	register("GangGarage", "Your cars", useGarage)
	register("GangExit", "Go outside", function(player)
		Headquarters.leave(player)
		return nil
	end)
	register("GangStashDoor", "Open", function(player, target)
		local gang, problem = getStashGang(player)
		if gang then
			Headquarters.open(target :: BasePart)
		end
		return problem
	end)
	register("GangStash", "Open", function(player, target)
		local gang, problem = getStashGang(player)
		if gang then
			local position = (target :: BasePart).Position
			GangServerService:OpenPage(player, "Stash", position, Headquarters.StashDistance)
		end
		return problem
	end)
end

local function isNameFineAsync(player: Player, name: string): boolean?
	-- The filter is a web call, so it can fail.
	local isDone, filtered = pcall(function()
		return TextService:FilterStringAsync(name, player.UserId, Enum.TextFilterContext.PublicChat)
			:GetNonChatStringForBroadcastAsync()
	end)
	if not isDone then
		warn(`[Gang] A name couldn't be checked: {filtered}`)
		return nil
	end
	return filtered == name
end

function Module:Init()
	GangServerService:Configure({
		Price = GangCatalog.Price,
		GetRecord = function(player)
			local data = DataServerService:GetData(player)
			return data and data.Gang
		end,
		Charge = function(player, amount, text)
			return CurrencyServerService:Purchase(player, amount, text, function()
				return true, nil
			end)
		end,
		Grant = function(player, amount, text)
			return CurrencyServerService:Grant(player, amount, text)
		end,
		TakeItems = takeItems,
		GiveItems = giveItems,
		IsStorable = function(itemId)
			local item = ItemCatalog.Items[itemId]
			return item ~= nil and not item.IsContraband
		end,
		GetHeadquartersPrice = function(id)
			local headquarters = GangCatalog.getHeadquarters(id)
			return headquarters and headquarters.Price
		end,
		GetUpgradePrice = GangCatalog.getUpgradePrice,
		SaleShare = GangCatalog.SaleShare,
		IsAtHeadquarters = Headquarters.isAtDoor,
		IsAtStash = Headquarters.isAtStash,
		IsLook = function(emblem, color, gang)
			return GangCatalog.isLook(
				emblem,
				color,
				if gang then GangProgress.getLevel(gang) else 1
			)
		end,
		IsNameFineAsync = isNameFineAsync,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		OnChanged = function(player, gang)
			player:SetAttribute(GANG_ATTRIBUTE, gang and gang.Id)
			updateTag(player, gang)
			if Headquarters.update(player, gang) then
				InteractionServerService:Notify(
					player,
					"👥 This isn't your headquarters anymore."
				)
			end
		end,
		Save = function(player)
			DataServerService:SaveSoon(player)
		end,
		SaveAsync = function(player)
			return DataServerService:SaveAsync(player)
		end,
	})
	DataServerService:ObserveLoaded(function(player)
		-- Studio keeps its own gangs, like its own profiles.
		GangStore.openAsync(
			if RunService:IsStudio() then `{GangCatalog.StoreName}Studio` else GangCatalog.StoreName,
			DataServerService:IsPersistent()
		)
		player.CharacterAdded:Connect(function(character)
			Headquarters.forget(player)
			character:WaitForChild("HumanoidRootPart", 10)
			updateTag(player, GangServerService:GetGang(player))
		end)
		GangServerService:LoadAsync(player)
	end)
	registerInteractions()
	Players.PlayerRemoving:Connect(Headquarters.release)
	-- Before any Start, which is when the prompts are made.
	Headquarters.start()
end

return Module

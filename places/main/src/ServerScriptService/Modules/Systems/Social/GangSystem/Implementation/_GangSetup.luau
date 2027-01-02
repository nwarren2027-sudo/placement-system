--!strict

const RunService = game:GetService("RunService")
const TextService = game:GetService("TextService")

const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const GangCatalog = require("./GangCatalog")
const GangRules = require("../SystemPackage/GangRules")
const GangServerService = require("../SystemPackage/GangServerService")
const GangStore = require("../SystemPackage/GangStore")
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

const TAG_NAME = "GangTag"
const TAG_DISTANCE = 60
-- On the player: the gang they are in, for other systems and every client.
const GANG_ATTRIBUTE = "GangId"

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
		Text = `{gang.Emblem} {gang.Name}`,
		Size = UDim2.fromScale(1, 1),
		TextColor3 = GangCatalog.getColor(gang.Color),
		TextStrokeTransparency = 0.3,
		Font = Panel.BoldFont,
	}, tag)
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
		IsLook = GangCatalog.isLook,
		IsNameFineAsync = isNameFineAsync,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		OnChanged = function(player, gang)
			player:SetAttribute(GANG_ATTRIBUTE, gang and gang.Id)
			updateTag(player, gang)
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
			character:WaitForChild("HumanoidRootPart", 10)
			updateTag(player, GangServerService:GetGang(player))
		end)
		GangServerService:LoadAsync(player)
	end)
end

return Module

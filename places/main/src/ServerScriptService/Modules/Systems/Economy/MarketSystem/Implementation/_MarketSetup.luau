--!strict

const CollectionService = game:GetService("CollectionService")

const CurrencyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Economy/CurrencySystem/SystemPackage/CurrencyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const InventoryServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InventorySystem/SystemPackage/InventoryServerService"
)
const JobPlanner = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/Implementation/JobPlanner"
)
const JobProps =
	require("@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/Implementation/JobProps")
const JobServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/JobSystem/SystemPackage/JobServerService"
)
const MarketCatalog = require("./MarketCatalog")
const MarketServerService = require("../SystemPackage/MarketServerService")

const IDLE_ANIMATION = "rbxassetid://507766388"
-- From the ground to the middle of someone standing on it.
const STAND_HEIGHT = 3

local Module = {}

local random = Random.new()

local function placeContactAsync(id: string)
	local contact = MarketCatalog.Contacts[id]
	local person = JobProps.createPersonAsync(contact.Name, contact.Look, contact.Position)
	local position = contact.Position + Vector3.yAxis * STAND_HEIGHT
	person:PivotTo(CFrame.lookAlong(position, contact.Facing))
	person:SetAttribute("Interaction", "Contact")
	person:SetAttribute("Contact", id)
	person:SetAttribute("ObjectText", contact.Name)
	person.Parent = workspace
	CollectionService:AddTag(person, "Interactable")
	local animation = Instance.new("Animation")
	animation.AnimationId = IDLE_ANIMATION
	local animator = person:FindFirstChildWhichIsA("Animator", true)
	if animator then
		local track = animator:LoadAnimation(animation)
		track.Looped = true
		track:Play()
	end
end

function Module:Init()
	MarketServerService:Configure({
		Goods = MarketCatalog.Goods :: any,
		Contacts = MarketCatalog.Contacts :: any,
		Stashes = MarketCatalog.Stashes,
		GetState = function(player)
			local data = DataServerService:GetData(player)
			return data and data.Market
		end,
		Purchase = function(player, price, text, deliver)
			return CurrencyServerService:Purchase(player, price, text, deliver)
		end,
		Grant = function(player, amount, text)
			return CurrencyServerService:Grant(player, amount, text)
		end,
		AddItem = function(player, id, amount)
			return InventoryServerService:Add(player, id, amount)
		end,
		RemoveItem = function(player, id, amount)
			return InventoryServerService:Remove(player, id, amount)
		end,
		StartPickup = function(player, from, onFinished)
			if JobServerService:GetShift(player) then
				return "Finish or quit the work you have first."
			end
			local plan = JobPlanner.createPickupPlan(from, onFinished)
			if not plan then
				return "There's nothing to pick up right now."
			end
			JobServerService:StartPlan(player, "Pickup", plan)
			return nil
		end,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		OnChanged = function(player)
			DataServerService:SaveSoon(player)
		end,
		Roll = function()
			return random:NextNumber()
		end,
	})
	InteractionServerService:Register("Contact", {
		ActionText = "Talk",
		ObjectText = "Contact",
		MaxDistance = 9,
		Use = function(player, target)
			local id = target:GetAttribute("Contact")
			if typeof(id) == "string" then
				MarketServerService:Open(player, id, target:GetPivot().Position)
			end
			return nil
		end,
	})
end

function Module:Start()
	for id in MarketCatalog.Contacts do
		task.spawn(placeContactAsync, id)
	end
end

return Module

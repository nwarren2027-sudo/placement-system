--!strict

const CustodyServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PrisonSystem/SystemPackage/CustodyServerService"
)
const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const InventoryServerService = require("../SystemPackage/InventoryServerService")
const ItemCatalog = require("./ItemCatalog")
const Pickups = require("./Pickups")

local Module = {}

local function saveSoon(player: Player)
	DataServerService:SaveSoon(player)
end

function Module:Init()
	InventoryServerService:Configure({
		Limits = {
			Items = ItemCatalog.Items :: any,
			BagSlots = ItemCatalog.BagSlots,
			StorageSlots = ItemCatalog.StorageSlots,
			Gear = ItemCatalog.GearLimit,
		},
		-- Homes set this.
		GetExtraStorage = function(player)
			return (player:GetAttribute("ExtraStorage") or 0) :: number
		end,
		GetInventory = function(player)
			local data = DataServerService:GetData(player)
			return data and data.Inventory
		end,
		CanEquip = function(player)
			return not CustodyServerService:IsHeld(player),
				"📦 You get your gear back when you're released."
		end,
		Notify = function(player, message)
			InteractionServerService:Notify(player, message)
		end,
		SpawnDrop = Pickups.drop,
		OnExchanged = saveSoon,
	})
	DataServerService:ObserveLoaded(function(player)
		InventoryServerService:Refresh(player)
	end)
	InteractionServerService:Register("Storage", {
		ActionText = "Open",
		ObjectText = "Your storage",
		MaxDistance = 8,
		Use = function(player, target)
			InventoryServerService:OpenStorage(player, target:GetPivot().Position)
			return nil
		end,
	})
	InteractionServerService:Register("Pickup", {
		ActionText = "Pick up",
		ObjectText = "Item",
		MaxDistance = 8,
		Use = function(player, target)
			local id, amount = target:GetAttribute("Item"), target:GetAttribute("Amount")
			local item = ItemCatalog.Items[id :: string]
			local wasAdded, problem =
				InventoryServerService:Add(player, id :: string, amount :: number)
			if not wasAdded or not item then
				return problem
			end
			target:Destroy()
			saveSoon(player)
			return `Picked up {amount} {item.Name}.`
		end,
	})
end

return Module

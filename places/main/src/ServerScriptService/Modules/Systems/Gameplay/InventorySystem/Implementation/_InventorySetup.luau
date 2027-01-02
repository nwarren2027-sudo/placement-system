--!strict

const DataServerService = require(
	"@game/ServerScriptService/Modules/Systems/Core/DataSystem/SystemPackage/DataServerService"
)
const InteractionServerService = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/InteractionSystem/SystemPackage/InteractionServerService"
)
const InventoryServerService = require("../SystemPackage/InventoryServerService")
const ItemCatalog = require("./ItemCatalog")
const Pickups = require("./Pickups")

-- Two players' saves are written separately. Saving both soon after items change hands keeps
-- short the time in which a server crash could keep only one side of it.
const SAVE_DELAY = 6

local Module = {}

local waitingSaves = {} :: { [Player]: boolean? }

local function saveSoon(player: Player)
	if waitingSaves[player] then
		return
	end
	waitingSaves[player] = true
	task.delay(SAVE_DELAY, function()
		waitingSaves[player] = nil
		DataServerService:RequestSave(player)
	end)
end

function Module:Init()
	InventoryServerService:Configure({
		Limits = {
			Items = ItemCatalog.Items :: any,
			BagSlots = ItemCatalog.BagSlots,
			StorageSlots = ItemCatalog.StorageSlots,
		},
		GetInventory = function(player)
			local data = DataServerService:GetData(player)
			return data and data.Inventory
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

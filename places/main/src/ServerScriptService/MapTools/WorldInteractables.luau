--!strict

--[[
	Marks the things players can use, for InteractionSystem to find. Changes nothing else,
	so it can also run by itself on a finished map.
]]

const CollectionService = game:GetService("CollectionService")

const TAG = "Interactable"
const KIND_ATTRIBUTE = "Interaction"
const KINDS = {
	ATM = "ATM",
	CashRegister = "Register",
	VaultDoor = "Vault",
} :: { [string]: string? }

local Module = {}

local function getKind(item: Instance): string?
	if item:IsA("Model") then
		return KINDS[item.Name]
	end
	-- Only houses have wooden doors with rooms behind them. Glass office doors are scenery.
	local isHouseDoor = item:IsA("BasePart")
		and item.Name == "Door"
		and item.Material == Enum.Material.Wood
	return if isHouseDoor then "HouseDoor" else nil
end

function Module.mark(root: Instance): { [string]: number }
	local counts = {}
	for _, item in root:GetDescendants() do
		local kind = getKind(item)
		if kind then
			item:SetAttribute(KIND_ATTRIBUTE, kind)
			CollectionService:AddTag(item, TAG)
			counts[kind] = (counts[kind] or 0) + 1
		end
	end
	return counts
end

return Module

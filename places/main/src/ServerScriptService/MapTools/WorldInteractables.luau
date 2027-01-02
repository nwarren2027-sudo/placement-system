--!strict

--[[
	Marks the things players can use, for InteractionSystem to find, and adds the public
	lockers. It can also run by itself on a finished map.
]]

const CollectionService = game:GetService("CollectionService")

const WorldProps = require("./WorldProps")

const TAG = "Interactable"
const KIND_ATTRIBUTE = "Interaction"
const KINDS = {
	ATM = "ATM",
	CashRegister = "Register",
	Dresser = "Storage",
	StorageLocker = "Storage",
	VaultDoor = "Vault",
} :: { [string]: string? }

-- A row beside the spawn plaza's park, facing the spawn.
const LOCKERS = { Start = Vector3.new(-1052, 10, -1222), Count = 4, Width = 2.2 }

local Module = {}

local function placeLockers(root: Instance)
	local old = root:FindFirstChild("PublicLockers")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "PublicLockers"
	for index = 0, LOCKERS.Count - 1 do
		local position = LOCKERS.Start + Vector3.zAxis * index * LOCKERS.Width
		local frame = CFrame.lookAlong(position, -Vector3.xAxis)
		WorldProps.place("Locker", frame, folder).Name = "StorageLocker"
	end
	folder.Parent = root
end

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
	placeLockers(root)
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

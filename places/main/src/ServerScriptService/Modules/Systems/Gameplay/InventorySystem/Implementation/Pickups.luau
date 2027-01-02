--!strict

const CollectionService = game:GetService("CollectionService")
const Debris = game:GetService("Debris")

const ItemCatalog = require("./ItemCatalog")
const ItemModels = require("./ItemModels")

const DROP_LIFETIME = 300
const MAX_DROPS_PER_PLAYER = 10
const DROP_REACH = 3

local Module = {}

local dropCounts = setmetatable({}, { __mode = "k" }) :: any

--[[
	Puts items on the ground under this position for anyone to pick up. Returns nil
	when there is no ground close below.
]]
function Module.spawn(id: string, amount: number, above: Vector3, ignore: Instance?): Part?
	local item = ItemCatalog.Items[id]
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = if ignore then { ignore } else {}
	params.RespectCanCollide = true
	local hit = workspace:Raycast(above, Vector3.yAxis * -20, params)
	if not item or not hit then
		return nil
	end
	local part = ItemModels.create(id)
	part.Anchored = true
	part.CFrame = CFrame.new(hit.Position + Vector3.yAxis * part.Size.Y / 2)
	part:SetAttribute("Item", id)
	part:SetAttribute("Amount", amount)
	part:SetAttribute("Interaction", "Pickup")
	part:SetAttribute("ObjectText", if amount > 1 then `{item.Name} x{amount}` else item.Name)
	CollectionService:AddTag(part, "Interactable")
	part.Parent = workspace
	return part
end

-- Drops items in front of the player. Returns false when they can't be put there.
function Module.drop(player: Player, id: string, amount: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local count = dropCounts[player] or 0
	if not character or not root or not root:IsA("BasePart") or count >= MAX_DROPS_PER_PLAYER then
		return false
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local ahead = root.CFrame.LookVector * DROP_REACH
	-- Against a wall, drop at the player's feet rather than on the far side.
	local isBlocked = workspace:Raycast(root.Position, ahead, params) ~= nil
	local above = root.Position + (if isBlocked then Vector3.zero else ahead)
	local part = Module.spawn(id, amount, above, character)
	if not part then
		return false
	end
	dropCounts[player] = count + 1
	part.Destroying:Once(function()
		dropCounts[player] -= 1
	end)
	Debris:AddItem(part, DROP_LIFETIME)
	return true
end

return Module

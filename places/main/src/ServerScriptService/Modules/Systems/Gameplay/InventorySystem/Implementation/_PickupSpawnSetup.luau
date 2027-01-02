--!strict

const Pickups = require("./Pickups")

const RESPAWN_SECONDS = 120
-- shortcut: free samples around the spawn plaza, until shops sell items.
const SPOTS = {
	{ Item = "WaterBottle", Amount = 2, Position = Vector3.new(-1112, 14, -1256) },
	{ Item = "Burger", Amount = 1, Position = Vector3.new(-1104, 14, -1256) },
	{ Item = "Flashlight", Amount = 1, Position = Vector3.new(-1096, 14, -1256) },
	{ Item = "Backpack", Amount = 1, Position = Vector3.new(-1088, 14, -1256) },
	{ Item = "FirstAidKit", Amount = 1, Position = Vector3.new(-1080, 14, -1256) },
}

local Module = {}

local function fill(spot: typeof(SPOTS[1]))
	local part = Pickups.spawn(spot.Item, spot.Amount, spot.Position)
	if not part then
		warn(`[Inventory] no ground under the {spot.Item} pickup`)
		return
	end
	part.Destroying:Once(function()
		task.delay(RESPAWN_SECONDS, fill, spot)
	end)
end

function Module:Start()
	for _, spot in SPOTS do
		fill(spot)
	end
end

return Module

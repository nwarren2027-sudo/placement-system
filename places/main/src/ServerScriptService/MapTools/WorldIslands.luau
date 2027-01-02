--!strict

--[[
	The five smaller islands. Their yards and paths shape the ground, so getPads and
	plan run before the terrain is written and buildAsync after it.
]]

const WorldFishingIsland = require("./WorldFishingIsland")
const WorldIslandKit = require("./WorldIslandKit")
const WorldLuxuryIsland = require("./WorldLuxuryIsland")
const WorldMangroveIsland = require("./WorldMangroveIsland")
const WorldRemoteIsland = require("./WorldRemoteIsland")
const WorldResortIsland = require("./WorldResortIsland")
const WorldTerrain = require("./WorldTerrain")

type Field = WorldTerrain.Field
export type Plan = {
	Paths: { [string]: { WorldIslandKit.Path } },
	Lines: { WorldTerrain.GradedLine },
}

const ISLANDS = {
	WorldLuxuryIsland,
	WorldResortIsland,
	WorldFishingIsland,
	WorldMangroveIsland,
	WorldRemoteIsland,
}
-- Plain blocks that held these places until now.
const LANDMARKS = {
	"HilltopMansion",
	"ResortHotel",
	"Lighthouse",
	"ObservationTower",
	"RustedWaterTower",
}

local Module = {}

Module.Pads = {} :: { WorldTerrain.Pad }
for _, island in ISLANDS do
	for _, pad in island.Pads do
		table.insert(Module.Pads, pad)
	end
end

--[[
	Needs the field's pads set, because paths meet the yards level.
]]
function Module.plan(field: Field): Plan
	local plan: Plan = { Paths = {}, Lines = {} }
	for _, island in ISLANDS do
		local paths = island.planPaths(field)
		plan.Paths[island.Name] = paths
		for _, line in WorldIslandKit.getGradedLines(paths) do
			table.insert(plan.Lines, line)
		end
	end
	return plan
end

function Module.buildAsync(field: Field, plan: Plan, districts: Instance, landmarks: Instance)
	for _, name in LANDMARKS do
		local block = landmarks:FindFirstChild(name)
		if block then
			block:Destroy()
		end
	end
	for _, island in ISLANDS do
		local folder = Instance.new("Folder")
		folder.Name = island.Name
		folder.Parent = districts
		island.buildAsync(field, plan.Paths[island.Name], folder)
		task.wait()
	end
end

return Module

--!strict

--[[
	Trees and shrubs for the whole map, copied from the mesh plants beside this
	module (the set made for Summit Bay). Each plant's pivot is at its foot.
]]

const WorldRoads = require("./WorldRoads")

type Kind = {
	Source: string,
	-- Recolors the leaves and leaves the trunk alone.
	Tint: Color3?,
	-- Only things with a trunk stop a player.
	TrunkWidth: number?,
}

const MANGROVE_GREEN = Color3.fromRGB(150, 205, 110)

const KINDS: { [string]: Kind? } = {
	RoyalPalm = { Source = "PalmA", TrunkWidth = 1.6 },
	CoconutPalm = { Source = "PalmB", TrunkWidth = 1.6 },
	DatePalm = { Source = "Palm", TrunkWidth = 2 },
	ShadeTree = { Source = "ShadeA", TrunkWidth = 1.8 },
	SmallShadeTree = { Source = "ShadeB", TrunkWidth = 1.8 },
	StreetTree = {
		Source = "TreeSlender",
		Tint = Color3.fromRGB(198, 226, 160),
		TrunkWidth = 1.2,
	},
	Hedge = { Source = "HedgeB" },
	Shrub = { Source = "ShrubGreen" },
	PinkShrub = { Source = "ShrubPink" },
	Fern = { Source = "Fern" },
	Laurel = { Source = "ShrubLaurel" },
	Bougainvillea = { Source = "Bougainvillea" },
	YellowFlowers = { Source = "FlowersYellow" },
	WildTree = { Source = "TreeSpreading", TrunkWidth = 1.6 },
	DeadTree = { Source = "DeadTree", TrunkWidth = 1.4 },
	Mangrove = { Source = "MangroveB", Tint = MANGROVE_GREEN, TrunkWidth = 1 },
	SmallMangrove = { Source = "MangroveA", Tint = MANGROVE_GREEN, TrunkWidth = 1 },
	Cattail = { Source = "Cattail" },
}

local Module = {}

--[[
	Plants one of KINDS. Position is the ground at its foot, scale is times its
	normal size, and random turns it.
]]
function Module.plant(
	name: string,
	position: Vector3,
	scale: number,
	random: Random,
	parent: Instance
)
	local kind = KINDS[name]
	if not kind then
		error(`There is no plant named {name}`)
	end
	local source = script.Parent.Plants:FindFirstChild(kind.Source)
	if not source or not source:IsA("Model") then
		error(`Plants has no model named {kind.Source}`)
	end
	local model = source:Clone()
	model.Name = name
	model:ScaleTo(scale)
	model:PivotTo(CFrame.new(position) * CFrame.Angles(0, random:NextNumber(0, 2 * math.pi), 0))
	for _, part in model:GetDescendants() do
		if part:IsA("SurfaceAppearance") then
			local mesh = part.Parent
			if kind.Tint and mesh and not mesh.Name:find("Trunk") then
				part.Color = kind.Tint
			end
		elseif part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.CastShadow = kind.TrunkWidth ~= nil
		end
	end
	if kind.TrunkWidth then
		-- Leaves let players through, so a hidden post stands in for the trunk.
		const POST_HEIGHT = 10
		local width = kind.TrunkWidth * scale
		local post = WorldRoads.createBox(
			"TrunkPost",
			Vector3.new(width, POST_HEIGHT, width),
			CFrame.new(position + Vector3.yAxis * POST_HEIGHT / 2),
			Color3.new(1, 1, 1)
		)
		post.Transparency = 1
		post.CastShadow = false
		post.Parent = model
	end
	model.Parent = parent
end

--[[
	Plants a palm of a random kind and size.
]]
function Module.palm(position: Vector3, random: Random, parent: Instance)
	const PALMS = { "RoyalPalm", "CoconutPalm", "RoyalPalm", "DatePalm" }
	local name = PALMS[random:NextInteger(1, #PALMS)]
	-- The date palm mesh is taller than the other two.
	local scale = random:NextNumber(0.95, 1.3) * if name == "DatePalm" then 0.8 else 1
	Module.plant(name, position, scale, random, parent)
end

return Module

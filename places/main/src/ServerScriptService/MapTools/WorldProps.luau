--!strict

--[[
	Street furniture, shop fittings, and display cars, copied from the models beside
	this module (the set made for Summit Bay). Each prop's pivot is on the ground,
	and its front faces -Z.
]]

const WorldRoads = require("./WorldRoads")

-- Flat or overhead things.
const OPEN_PROPS = {
	ArtBoats = true,
	ArtCoast = true,
	["Carpet 1"] = true,
	CeilingLight = true,
	ChalkBoard = true,
	CorkBoard = true,
	Grate = true,
	Manhole = true,
	RazorCoil = true,
	["Rug 2"] = true,
} :: { [string]: boolean? }
-- Big things whose own shape stops players, so they can walk around or board them.
const SOLID_PROPS = {
	BeachBar = true,
	Bleachers = true,
	BoatTrailer = true,
	BusStop = true,
	Carousel = true,
	CargoShip = true,
	Container = true,
	FerrisWheel = true,
	Gazebo = true,
	GolfCart = true,
	LifeguardTower = true,
	Lighthouse = true,
	JetSki = true,
	Lounger = true,
	LuxuryYacht = true,
	MetalDetector = true,
	MotorYacht = true,
	PatrolBoat = true,
	PortCrane = true,
	ProcessUnit = true,
	QuayCrane = true,
	RadarDish = true,
	ReachStacker = true,
	RuinedHouse = true,
	RustyWaterTower = true,
	SailingYacht = true,
	Silo = true,
	Smokestack = true,
	Speedboat = true,
	StorageTank = true,
	TentA = true,
	TentB = true,
	ThatchedHut = true,
	Superyacht = true,
	TikiBar = true,
	Trawler = true,
	UmbrellaTable = true,
	WreckedBoat = true,
} :: { [string]: boolean? }
-- Poles with arms overhead only get in the way at the pole.
const POLES = {
	BeachUmbrella = { Width = 0.5, Z = 0 },
	Hoop = { Width = 1.4, Z = 3.4 },
	StreetLight = { Width = 1, Z = 0 },
	TelephonePole = { Width = 1.4, Z = 0 },
} :: { [string]: { Width: number, Z: number }? }
const CARS = { "CarWhite", "PickupBronze", "UtilityBlack", "CarBlue", "PickupWhite" }
const PAINTS = {
	Color3.fromRGB(150, 28, 32),
	Color3.fromRGB(28, 62, 118),
	Color3.fromRGB(202, 203, 209),
	Color3.fromRGB(38, 40, 44),
	Color3.fromRGB(38, 92, 74),
	Color3.fromRGB(214, 150, 48),
}

local Module = {}

function Module.place(name: string, cframe: CFrame, parent: Instance): Model
	local source = script.Parent.Props:FindFirstChild(name)
	if not source or not source:IsA("Model") then
		error(`Props has no model named {name}`)
	end
	local model = source:Clone()
	local poleSpec = POLES[name]
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = SOLID_PROPS[name] == true
			part.CanTouch = false
		elseif part:IsA("Light") then
			-- The city has hundreds of lamps, too many to cast shadows.
			part.Shadows = false
		end
	end
	model:PivotTo(cframe)
	if poleSpec then
		const HEIGHT = 12
		local pole = WorldRoads.createBox(
			"Pole",
			Vector3.new(poleSpec.Width, HEIGHT, poleSpec.Width),
			cframe * CFrame.new(0, HEIGHT / 2, poleSpec.Z),
			Color3.new(1, 1, 1)
		)
		pole.Transparency = 1
		pole.CastShadow = false
		pole.Parent = model
	elseif not OPEN_PROPS[name] and not SOLID_PROPS[name] then
		-- One plain box is cheaper to bump into than the detailed meshes.
		local boxFrame, size = model:GetBoundingBox()
		local blocker = WorldRoads.createBox("Blocker", size, boxFrame, Color3.new(1, 1, 1))
		blocker.Transparency = 1
		blocker.CastShadow = false
		blocker.CanQuery = false
		blocker.Parent = model
	end
	model.Parent = parent
	return model
end

const CONTAINER_PAINTS = {
	Color3.fromRGB(176, 62, 48),
	Color3.fromRGB(44, 88, 140),
	Color3.fromRGB(48, 118, 92),
	Color3.fromRGB(214, 138, 52),
	Color3.fromRGB(196, 196, 190),
	Color3.fromRGB(120, 74, 60),
}
Module.ContainerSize = Vector3.new(44, 11, 11)

--[[
	A shipping container in a random color. It lies along the frame's X, and the
	frame is at its foot.
]]
function Module.container(cframe: CFrame, random: Random, parent: Instance): Model
	local model = Module.place("Container", cframe, parent)
	local skin = model:FindFirstChildWhichIsA("SurfaceAppearance", true)
	if skin then
		skin.Color = CONTAINER_PAINTS[random:NextInteger(1, #CONTAINER_PAINTS)]
	end
	return model
end

--[[
	Rows of containers side by side, each row up to maxTiers high. The frame is on
	the ground in the middle of the block.
]]
function Module.containerBlock(
	cframe: CFrame,
	rows: number,
	maxTiers: number,
	random: Random,
	parent: Instance
)
	const GAP = 0.6
	local size = Module.ContainerSize
	for row = 1, rows do
		local z = (row - (rows + 1) / 2) * (size.Z + GAP)
		for tier = 1, random:NextInteger(1, maxTiers) do
			Module.container(cframe * CFrame.new(0, (tier - 1) * size.Y, z), random, parent)
		end
	end
end

--[[
	Parks a car that is only for show, in a random model and color.
]]
function Module.car(cframe: CFrame, random: Random, parent: Instance)
	local name = CARS[random:NextInteger(1, #CARS)]
	local model = Module.place(name, cframe, parent)
	local body = model:FindFirstChild("body", true) or model:FindFirstChild("LF_door", true)
	local paint = PAINTS[random:NextInteger(1, #PAINTS)]
	local original = if body and body:IsA("BasePart") then body.Color else nil
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") or part.Name == "Blocker" then
			continue
		end
		-- The suspension and door linings can't be seen on a parked car.
		if not part:IsA("MeshPart") or part.Name:find("_int$") or part.Transparency >= 1 then
			part:Destroy()
		elseif original and part.Color == original then
			part.Color = paint
		end
	end
	model.Name = "DisplayCar"
end

--[[
	A plainer mix of parked cars. The city pack's cars are one mesh each, but only
	come in blue, so some of the painted ones are mixed in.
]]
function Module.cityCar(cframe: CFrame, random: Random, parent: Instance)
	const PAINTED_SHARE = 0.6
	const CITY_CARS = { "MuscleCar", "Sedan", "Van", "CarMedium", "CarSmall", "Taxi" }
	if random:NextNumber() < PAINTED_SHARE then
		Module.car(cframe, random, parent)
		return
	end
	local name = CITY_CARS[random:NextInteger(1, #CITY_CARS)]
	Module.place(name, cframe, parent).Name = "DisplayCar"
end

return Module

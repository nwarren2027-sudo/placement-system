--!strict

const DealerCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/GarageSystem/Implementation/DealerCatalog"
)
const VehicleCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/Implementation/VehicleCatalog"
)
const VehicleLook = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/SystemPackage/VehicleLook"
)
const VehiclePhysics = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/VehicleSystem/SystemPackage/VehiclePhysics"
)

type Car = { Model: string, [string]: any }
type Offer = { Price: number, Name: string, Key: string, Value: (string | number)? }
export type Option = {
	Id: string,
	Name: string,
	Price: number,
	Color: Color3?,
	-- For wheels: the car they come from.
	From: string?,
}
-- Look options are bought one at a time and replace each other. Levels are bought in order.
export type Kind = { Id: string, Name: string, Options: { Option }?, Levels: number? }

-- The option that puts back what the car came with.
const STOCK = "Stock"
const MAX_LEVEL = 3
-- What work costs besides its share of the car's price.
const LEVEL_PRICE, LEVEL_SHARE = 400, 0.04
const REPAIR_PRICE, REPAIR_SHARE = 2, 0.0001

local function rgb(
	id: string,
	name: string,
	price: number,
	red: number,
	green: number,
	blue: number
)
	return { Id = id, Name = name, Price = price, Color = Color3.fromRGB(red, green, blue) }
end

local Module = {}

Module.Kinds = {
	{ Id = "Repair", Name = "Repair" },
	{
		Id = "Paint",
		Name = "Paint",
		Options = {
			{ Id = STOCK, Name = "Original", Price = 300 },
			rgb("White", "White", 500, 236, 238, 240),
			rgb("Silver", "Silver", 500, 160, 164, 170),
			rgb("Black", "Black", 500, 24, 25, 28),
			rgb("Red", "Red", 650, 176, 26, 32),
			rgb("Orange", "Orange", 650, 226, 104, 28),
			rgb("Yellow", "Yellow", 650, 240, 190, 40),
			rgb("Green", "Green", 650, 34, 110, 66),
			rgb("Blue", "Blue", 650, 24, 84, 176),
			rgb("Navy", "Navy", 650, 22, 36, 74),
			rgb("Teal", "Teal", 900, 22, 158, 160),
			rgb("Purple", "Purple", 900, 98, 48, 150),
			rgb("Pink", "Pink", 900, 236, 110, 168),
		},
	},
	{
		Id = "Wheels",
		Name = "Wheels",
		Options = {
			{ Id = STOCK, Name = "Original", Price = 400 },
			{ Id = "Sport", Name = "Sport", Price = 1200, From = "Sports" },
			{ Id = "Split", Name = "Split Spoke", Price = 1600, From = "Coupe" },
			{ Id = "Rugged", Name = "Rugged", Price = 2000, From = "Pickup" },
		},
	},
	{
		Id = "Rims",
		Name = "Rim color",
		Options = {
			{ Id = STOCK, Name = "Original", Price = 200 },
			rgb("Chrome", "Chrome", 350, 214, 217, 222),
			rgb("Black", "Black", 350, 26, 26, 29),
			rgb("Gold", "Gold", 800, 206, 160, 62),
			rgb("Bronze", "Bronze", 500, 140, 98, 62),
			rgb("Red", "Red", 500, 182, 28, 34),
			rgb("Blue", "Blue", 500, 28, 92, 190),
		},
	},
	{
		Id = "Glow",
		Name = "Underglow",
		Options = {
			{ Id = STOCK, Name = "None", Price = 100 },
			rgb("Blue", "Blue", 1500, 40, 130, 255),
			rgb("Red", "Red", 1500, 255, 40, 50),
			rgb("Green", "Green", 1500, 60, 255, 110),
			rgb("Purple", "Purple", 1500, 170, 70, 255),
			rgb("Pink", "Pink", 1500, 255, 80, 180),
			rgb("White", "White", 1500, 240, 245, 255),
		},
	},
	{ Id = "Engine", Name = "Engine", Levels = MAX_LEVEL },
	{ Id = "Brakes", Name = "Brakes", Levels = MAX_LEVEL },
	{ Id = "Tires", Name = "Tires", Levels = MAX_LEVEL },
} :: { Kind }

local function findOption(kindId: string, optionId: string?): Option?
	for _, kind in Module.Kinds do
		local options = kind.Options
		if kind.Id ~= kindId or not options then
			continue
		end
		for _, option in options do
			if option.Id == optionId then
				return option
			end
		end
	end
	return nil
end

-- shortcut: these bodies are one mesh with its color in the texture, so paint can't change it;
-- they need a texture with the body left clear.
function Module.canPaint(modelId: string): boolean
	return VehicleCatalog.Vehicles[modelId].WheelSpots == nil
end

--[[
	What an option would do to a car and what it costs, or nil when the car can't have it
	or already does.
]]
function Module.getOffer(car: Car, kindId: string, optionId: string): Offer?
	local value = DealerCatalog.getValue(car.Model)
	if kindId == "Repair" then
		local missing = 100 - math.ceil(car.Condition or 100)
		if missing <= 0 then
			return nil
		end
		local price = math.ceil(missing * (REPAIR_PRICE + value * REPAIR_SHARE))
		return { Price = price, Name = "Repair", Key = "Condition", Value = nil }
	end
	for _, kind in Module.Kinds do
		if kind.Id == kindId and kind.Levels then
			local level = (car[kindId] or 0) + 1
			if level > kind.Levels or optionId ~= tostring(level) then
				return nil
			end
			return {
				Price = math.round((LEVEL_PRICE + value * LEVEL_SHARE) * level / 10) * 10,
				Name = `{kind.Name} level {level}`,
				Key = kindId,
				Value = level,
			}
		end
	end
	local option = findOption(kindId, optionId)
	local isWorn = option and option.Id == (car[kindId] or STOCK)
	if not option or isWorn or (kindId == "Paint" and not Module.canPaint(car.Model)) then
		return nil
	end
	return {
		Price = option.Price,
		Name = `{option.Name} {string.lower(kindId)}`,
		Key = kindId :: string,
		Value = if option.Id == STOCK then nil else option.Id,
	}
end

-- How a saved car looks, and the car its wheels come from when they aren't its own.
function Module.getLook(car: Car): (VehicleLook.Look, string?)
	local function getColor(kindId: string): Color3?
		local option = findOption(kindId, car[kindId])
		return option and option.Color
	end
	local wheels = findOption("Wheels", car.Wheels)
	local wheelsFrom = wheels and wheels.From
	return {
		Paint = getColor("Paint"),
		HasNewWheels = wheelsFrom ~= nil,
		RimColor = getColor("Rims"),
		Glow = getColor("Glow"),
	},
		wheelsFrom
end

function Module.getTuning(car: Car): VehiclePhysics.Tuning
	return {
		Engine = car.Engine or 0,
		Brakes = car.Brakes or 0,
		Tires = car.Tires or 0,
		Condition = math.ceil(car.Condition or 100),
	}
end

return Module

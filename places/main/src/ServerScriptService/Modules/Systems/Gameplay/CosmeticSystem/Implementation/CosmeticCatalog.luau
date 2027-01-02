--!strict

--[[
	Everything players can wear. The clothes and hair are free ones that Roblox itself made.
	Those with a Tint are the city's own colors of them, and those with a Prop are made from
	the city's own models.
]]

const CosmeticTypes = require("../SystemPackage/CosmeticTypes")

export type Asset = { Id: number, Type: Enum.AccessoryType }
export type Prop = {
	-- In MapTools.Props, or the id of an item.
	Model: string?,
	Item: string?,
	-- How tall or wide it is at most.
	Size: number,
	-- From the top of the head.
	Offset: CFrame?,
}
export type Cosmetic = {
	Name: string,
	Slot: CosmeticTypes.Slot,
	Tab: string,
	Store: string,
	Price: number,
	Assets: { Asset },
	Tint: Color3?,
	Prop: Prop?,
	Order: number,
}

local Module = {}

Module.Tabs = { "Hair", "Tops", "Bottoms", "Shoes", "Extras" }
const TABS: { [CosmeticTypes.Slot]: string } = {
	Hair = "Hair",
	Top = "Tops",
	Jacket = "Tops",
	Bottom = "Bottoms",
	Shoes = "Shoes",
	Hat = "Extras",
	Face = "Extras",
	Neck = "Extras",
}
Module.BarberStore = "Barber shop"
const BARBER = Module.BarberStore
const COASTLINE, THREAD = "Coastline Clothing", "Thread & Tide"
const THRIFT, MAISON, KICKS = "Second Wave Thrift", "Maison Rivera", "Kickflip Sneakers"
Module.ClothingStores = { COASTLINE, THREAD, THRIFT, MAISON, KICKS }

const TEAL = Color3.fromRGB(70, 214, 200)
const CORAL = Color3.fromRGB(255, 128, 112)
const PINK = Color3.fromRGB(255, 130, 200)
const SUN = Color3.fromRGB(255, 214, 92)
const NAVY = Color3.fromRGB(62, 84, 140)

-- The ids are saved with players. Never rename or reuse one.
local cosmetics = {} :: { [string]: Cosmetic? }
Module.Cosmetics = cosmetics
local count = 0

local function add(
	id: string,
	name: string,
	slot: CosmeticTypes.Slot,
	store: string,
	price: number,
	assets: { Asset },
	options: { Tint: Color3?, Prop: Prop? }?
)
	count += 1
	cosmetics[id] = {
		Name = name,
		Slot = slot,
		Tab = TABS[slot],
		Store = store,
		Price = price,
		Assets = assets,
		Tint = options and options.Tint,
		Prop = options and options.Prop,
		Order = count,
	}
end

local function addHair(id: string, name: string, price: number, asset: number, tint: Color3?)
	local assets = { { Id = asset, Type = Enum.AccessoryType.Hair } }
	add(id, name, "Hair", BARBER, price, assets, { Tint = tint })
end

local function addTop(
	id: string,
	name: string,
	store: string,
	price: number,
	asset: number,
	tint: Color3?
)
	local assets = { { Id = asset, Type = Enum.AccessoryType.TShirt } }
	add(id, name, "Top", store, price, assets, { Tint = tint })
end

local function addSweater(id: string, name: string, store: string, price: number, asset: number)
	add(id, name, "Top", store, price, { { Id = asset, Type = Enum.AccessoryType.Sweater } })
end

local function addJacket(
	id: string,
	name: string,
	store: string,
	price: number,
	asset: number,
	tint: Color3?
)
	local assets = { { Id = asset, Type = Enum.AccessoryType.Jacket } }
	add(id, name, "Jacket", store, price, assets, { Tint = tint })
end

local function addPants(
	id: string,
	name: string,
	store: string,
	price: number,
	asset: number,
	tint: Color3?
)
	local assets = { { Id = asset, Type = Enum.AccessoryType.Pants } }
	add(id, name, "Bottom", store, price, assets, { Tint = tint })
end

local function addShorts(id: string, name: string, store: string, price: number, asset: number)
	add(id, name, "Bottom", store, price, { { Id = asset, Type = Enum.AccessoryType.Shorts } })
end

local function addShoes(
	id: string,
	name: string,
	price: number,
	left: number,
	right: number,
	tint: Color3?
)
	add(id, name, "Shoes", KICKS, price, {
		{ Id = left, Type = Enum.AccessoryType.LeftShoe },
		{ Id = right, Type = Enum.AccessoryType.RightShoe },
	}, { Tint = tint })
end

addHair("SleekBlack", "Short and sleek, black", 150, 9243992729)
addHair("SleekBrown", "Short and sleek, brown", 150, 6993758617)
addHair("SidePartBrown", "Side part, brown", 150, 7193419595)
addHair("SidePartBlack", "Side part, black", 150, 9244021842)
addHair("CurlyFadeBlack", "Curly fade, black", 200, 7193405096)
addHair("CurlyFadeBrown", "Curly fade, brown", 200, 9244010432)
addHair("ShortCurlsBlack", "Short curls, black", 200, 7193452166)
addHair("ShortCurlsRed", "Short curls, red", 200, 9244145658)
addHair("AfroBlack", "Curly afro, black", 250, 7193450455)
addHair("AfroBrown", "Curly afro, brown", 250, 7193451306)
addHair("WavesBrown", "Wavy middle part, brown", 250, 7193448258)
addHair("WavesBlonde", "Wavy middle part, blonde", 250, 7193445686)
addHair("SurferBlonde", "Surfer, blonde", 250, 9244029916)
addHair("SurferBlack", "Surfer, black", 250, 9174353649)
addHair("DreadsBlack", "Swept dreads, black", 300, 9174355709)
addHair("DreadsBrown", "Swept dreads, brown", 300, 9244070571)
addHair("TopKnotBlack", "Top knot, black", 300, 9174354743)
addHair("PonytailBlack", "Ponytail, black", 250, 7193442167)
addHair("PonytailRed", "Ponytail, red", 250, 7193444640)
addHair("BangsBlack", "Straight bangs, black", 250, 6993754725)
addHair("BangsBlonde", "Straight bangs, blonde", 250, 7193448988)
addHair("BraidsBlack", "Braids, black", 350, 7193454569)
addHair("BraidsBrown", "Braids, brown", 350, 9244150641)
addHair("WavesPink", "Neon pink waves", 1500, 7193445686, PINK)
addHair("BangsTeal", "Lagoon bangs", 1500, 7193448988, TEAL)
addHair("SurferCoral", "Sunset surfer", 1500, 9244029916, CORAL)

addTop("TeeTeal", "Lagoon tee", COASTLINE, 180, 9112474888, TEAL)
addTop("TeeCoral", "Sunset tee", COASTLINE, 180, 9112474888, CORAL)
addTop("TeeSun", "Sunshine tee", COASTLINE, 180, 9112474888, SUN)
addTop("TeeGray", "Plain tee", THRIFT, 60, 9112474888)
addTop("StripedBlack", "Striped tee, black", THRIFT, 90, 9119670803)
addTop("StripedWhite", "Striped tee, white", THRIFT, 90, 9112483644)
addTop("BaseballBlack", "Baseball tee, black", THREAD, 260, 9120031517)
addTop("BaseballRed", "Baseball tee, red", THREAD, 260, 7178740556)
addSweater("KnitBeige", "Knit sweater, beige", THREAD, 420, 6984769289)
addSweater("KnitGray", "Knit sweater, gray", THREAD, 420, 9240758221)
addSweater("KnitBlack", "Knit sweater, black", MAISON, 900, 9240757332)
addJacket("HoodieTeal", "Zip hoodie, teal", COASTLINE, 480, 8648389231)
addJacket("HoodieOrange", "Zip hoodie, orange", COASTLINE, 480, 6984765766)
addJacket("HoodieBlack", "Zip hoodie, black", THREAD, 480, 7192553841)
addJacket("DenimLight", "Denim jacket", THREAD, 650, 8516609675)
addJacket("DenimPink", "Flamingo denim jacket", THREAD, 950, 8516612751, PINK)
addJacket("HoodedGray", "Hooded jacket", THRIFT, 280, 8516620262)
addJacket("ParkaBrown", "Parka", THRIFT, 340, 8648397446)
addJacket("LeatherBrown", "Leather jacket, brown", THRIFT, 700, 6984767443)
addJacket("LeatherWhite", "Leather jacket, white", MAISON, 4200, 7192546798)
addJacket("TrenchWhite", "Trench coat", MAISON, 5200, 8648380153)
addJacket("CoatStriped", "Striped business coat", MAISON, 6500, 8516648620)
addJacket("CoatSalmon", "Salmon business coat", MAISON, 6500, 8516655378)
addJacket("CoatTeal", "Bay club coat", MAISON, 12000, 8516638468, TEAL)

addShorts("TrunksBlue", "Floral trunks, blue", COASTLINE, 220, 7192685245)
addShorts("TrunksWhite", "Floral trunks, white", COASTLINE, 220, 9274635732)
addShorts("Bermudas", "Bermuda shorts", COASTLINE, 240, 9174391966)
addPants("SweatsGray", "Sweatpants, gray", THRIFT, 120, 7192664790)
addPants("SweatsNavy", "Sweatpants, navy", THREAD, 260, 7192664790, NAVY)
addPants("SweatsBlack", "Sweatpants, black", THREAD, 260, 6984763785)
addPants("CargoBrown", "Cargo pants, brown", THRIFT, 190, 6984740059)
addPants("CargoBlack", "Cargo pants, black", THREAD, 380, 9112492265)
addPants("RiderBrown", "Rider pants", MAISON, 2400, 8721985925)
addPants("LeatherPants", "White leather pants", MAISON, 3600, 7192681239)

addShoes("SneakersGray", "Sneakers, gray", 300, 7193165925, 7193166879)
addShoes("SneakersWhite", "Sneakers, white", 300, 9482987287, 9482991343)
addShoes("CanvasWhite", "Canvas shoes, white", 180, 9481782649, 9481786623)
addShoes("CanvasGray", "Canvas shoes, gray", 180, 9483690316, 9483697460)
addShoes("CanvasTeal", "Canvas shoes, lagoon", 260, 9481782649, 9481786623, TEAL)
addShoes("CanvasCoral", "Canvas shoes, sunset", 260, 9481782649, 9481786623, CORAL)
addShoes("SneakersSun", "Sneakers, sunshine", 900, 9482987287, 9482991343, SUN)
addShoes("SneakersPink", "Sneakers, flamingo", 900, 9482987287, 9482991343, PINK)

const FACE, HAT, NECK = Enum.AccessoryType.Face, Enum.AccessoryType.Hat, Enum.AccessoryType.Neck
add("ShadesOrange", "Orange shades", "Face", COASTLINE, 150, { { Id = 376527500, Type = FACE } })
add("Aviators", "Aviators", "Face", MAISON, 1800, { { Id = 376526673, Type = FACE } })
add("ShellNecklace", "Shell necklace", "Neck", COASTLINE, 200, { { Id = 376527115, Type = NECK } })
add("Fedora", "Fedora", "Hat", MAISON, 2600, { { Id = 3409612660, Type = HAT } })
add("ConeHat", "Traffic cone", "Hat", THRIFT, 350, {}, { Prop = { Model = "Cone", Size = 1.9 } })
add(
	"CakeHat",
	"Cake on top",
	"Hat",
	THRIFT,
	350,
	{},
	{ Prop = { Item = "CakeSlice", Size = 1.3, Offset = CFrame.new(-0.18, -0.08, 0) } }
)
add("MelonHat", "Melon cap", "Hat", COASTLINE, 350, {}, {
	Prop = { Item = "Watermelon", Size = 1.6 },
})

return Module

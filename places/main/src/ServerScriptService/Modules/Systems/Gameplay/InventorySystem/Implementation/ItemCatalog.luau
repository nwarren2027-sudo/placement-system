--!strict

const InventoryRules = require("../SystemPackage/InventoryRules")

export type Look = {
	MeshId: string,
	TextureId: string,
	Scale: Vector3,
	Size: Vector3,
	-- Where the hand grips the item, or where it sits on the torso.
	Hold: CFrame?,
	-- Shines from the item's front while it is held.
	HasLight: boolean?,
}
export type Item = InventoryRules.Item & {
	Description: string,
	-- The tab it is under in shops: Food, Drinks, Supplies, or Gear. Shops don't sell Goods.
	Category: string,
	Look: Look,
}

local Module = {}

Module.BagSlots = 12
Module.StorageSlots = 40
Module.GearLimit = 3

-- The keys are saved in profiles, so never rename or reuse one.
Module.Items = {
	Flashlight = {
		Name = "Flashlight",
		Description = "Lights up dark places. Click or tap to switch it.",
		MaxStack = 1,
		EquipSlot = "Hands",
		Category = "Supplies",
		Look = {
			MeshId = "rbxassetid://115955313",
			TextureId = "rbxassetid://115984370",
			Scale = Vector3.one * 0.6,
			Size = Vector3.new(0.3, 0.3, 1.5),
			Hold = CFrame.new(0, 0, 0.4),
			HasLight = true,
		},
	},
	Backpack = {
		Name = "Backpack",
		Description = "Adds 8 bag slots while you wear it.",
		MaxStack = 1,
		EquipSlot = "Back",
		ExtraSlots = 8,
		Category = "Supplies",
		Look = {
			MeshId = "rbxassetid://6461426751",
			TextureId = "rbxassetid://6264206308",
			Scale = Vector3.one * 0.9,
			Size = Vector3.new(1.6, 2, 1.1),
			Hold = CFrame.new(0, 0.05, 0.75) * CFrame.Angles(0, math.pi, 0),
		},
	},
	WaterBottle = {
		Name = "Water",
		Description = "A cold bottle of water.",
		MaxStack = 10,
		EquipSlot = "Hands",
		Category = "Drinks",
		Look = {
			MeshId = "rbxassetid://5645457673",
			TextureId = "rbxassetid://4866095834",
			Scale = Vector3.one * 0.22,
			Size = Vector3.new(0.45, 1.15, 0.45),
		},
	},
	Burger = {
		Name = "Burger",
		Description = "Fresh off the grill.",
		MaxStack = 10,
		EquipSlot = "Hands",
		Category = "Food",
		Look = {
			MeshId = "rbxassetid://10295114457",
			TextureId = "rbxassetid://10295103222",
			Scale = Vector3.one * 0.18,
			Size = Vector3.new(0.6, 0.45, 1.2),
			Hold = CFrame.new(0, -0.15, 0.4),
		},
	},
	FirstAidKit = {
		Name = "First aid kit",
		Description = "Bandages and basics in a tough case.",
		MaxStack = 3,
		EquipSlot = "Hands",
		Category = "Supplies",
		Look = {
			MeshId = "rbxassetid://45021509",
			TextureId = "rbxassetid://45021236",
			Scale = Vector3.one * 0.8,
			Size = Vector3.new(1.6, 1.1, 0.5),
			Hold = CFrame.new(0, 0.5, 0),
		},
	},
	PizzaSlice = {
		Name = "Pizza slice",
		Description = "Pepperoni, straight from the oven.",
		MaxStack = 10,
		EquipSlot = "Hands",
		Category = "Food",
		Look = {
			MeshId = "rbxassetid://22589477",
			TextureId = "rbxassetid://22589467",
			Scale = Vector3.one * 0.7,
			Size = Vector3.new(0.7, 0.3, 1),
		},
	},
	CakeSlice = {
		Name = "Cake slice",
		Description = "Strawberry cake with a cherry on top.",
		MaxStack = 10,
		EquipSlot = "Hands",
		Category = "Food",
		Look = {
			MeshId = "rbxassetid://16211718",
			TextureId = "rbxassetid://16211592",
			Scale = Vector3.one * 0.55,
			Size = Vector3.new(0.6, 0.8, 0.6),
		},
	},
	Watermelon = {
		Name = "Watermelon",
		Description = "A cool, juicy slice.",
		MaxStack = 10,
		EquipSlot = "Hands",
		Category = "Food",
		Look = {
			MeshId = "rbxassetid://22770654",
			TextureId = "rbxassetid://22770653",
			Scale = Vector3.one * 0.6,
			Size = Vector3.new(0.7, 0.7, 0.4),
		},
	},
	Cola = {
		Name = "Cola",
		Description = "An ice-cold can with plenty of fizz.",
		MaxStack = 10,
		EquipSlot = "Hands",
		Category = "Drinks",
		Look = {
			MeshId = "rbxassetid://10470609",
			TextureId = "rbxassetid://10470600",
			Scale = Vector3.one * 0.75,
			Size = Vector3.new(0.45, 0.77, 0.45),
		},
	},
	-- Gear. What it does in a fight is in CombatCatalog.
	Skillet = {
		Name = "Iron skillet",
		Description = "Quick to swing. Breakfast not included.",
		MaxStack = 1,
		EquipSlot = "Hands",
		Category = "Gear",
		IsGear = true,
		Look = {
			MeshId = "rbxassetid://24342877",
			TextureId = "rbxassetid://24342832",
			Scale = Vector3.one * 2,
			Size = Vector3.new(1, 0.8, 3),
			Hold = CFrame.new(0.15, 0, -1.2, 0, 0, 1, 1, 0, 0, 0, 1, 0),
		},
	},
	Slugger = {
		Name = "Harbor slugger",
		Description = "A dockyard league bat with a longer reach.",
		MaxStack = 1,
		EquipSlot = "Hands",
		Category = "Gear",
		IsGear = true,
		Look = {
			MeshId = "rbxassetid://54983181",
			TextureId = "rbxassetid://54983107",
			Scale = Vector3.one * 1.5,
			Size = Vector3.new(0.3, 0.35, 4.25),
			Hold = CFrame.new(0, 0, -0.9) * CFrame.Angles(math.pi / 2, 0, 0),
		},
	},
	StarMallet = {
		Name = "Star mallet",
		Description = "Slow to swing, and nothing hits harder.",
		MaxStack = 1,
		EquipSlot = "Hands",
		Category = "Gear",
		IsGear = true,
		Look = {
			MeshId = "rbxassetid://45021486",
			TextureId = "rbxassetid://45021124",
			Scale = Vector3.one * 1,
			Size = Vector3.new(1.3, 2.3, 6.8),
			Hold = CFrame.new(0.15, -0.25, -0.5) * CFrame.Angles(math.pi / 2, 0, 0),
		},
	},
	PaintBlaster = {
		Name = "Paint blaster",
		Description = "Splashes paint at anyone within 30 studs.",
		MaxStack = 1,
		EquipSlot = "Hands",
		Category = "Gear",
		IsGear = true,
		Look = {
			MeshId = "rbxassetid://678069525",
			TextureId = "rbxassetid://678068755",
			Scale = Vector3.one * 0.5,
			Size = Vector3.new(0.5, 1.4, 1.9),
			Hold = CFrame.new(0, -0.5, 0.5),
		},
	},
	RetroZapper = {
		Name = "Retro zapper",
		Description = "A toy ray that stings from 60 studs away.",
		MaxStack = 1,
		EquipSlot = "Hands",
		Category = "Gear",
		IsGear = true,
		Look = {
			MeshId = "rbxassetid://391833400",
			TextureId = "rbxassetid://391941220",
			Scale = Vector3.one * 1.25,
			Size = Vector3.new(0.75, 1, 1.75),
			Hold = CFrame.new(0, -0.4, 1),
		},
	},
	FloatVest = {
		Name = "Float vest",
		Description = "Foam that soaks up 25 damage in a fight.",
		MaxStack = 1,
		EquipSlot = "Body",
		Category = "Gear",
		IsGear = true,
		Look = {
			MeshId = "rbxassetid://90777913965167",
			TextureId = "rbxassetid://18257283",
			Scale = Vector3.one * 1,
			Size = Vector3.new(2, 1.8, 1.9),
			Hold = CFrame.new(0, 0.16, 0),
		},
	},
	GuardVest = {
		Name = "Guard vest",
		Description = "Padded plates that soak up 50 damage in a fight.",
		MaxStack = 1,
		EquipSlot = "Body",
		Category = "Gear",
		IsGear = true,
		Look = {
			MeshId = "rbxassetid://3533651346",
			TextureId = "rbxassetid://3533641115",
			Scale = Vector3.one * 1,
			Size = Vector3.new(4.6, 2.2, 2),
			Hold = CFrame.new(0, 0.5, -0.08),
		},
	},
	-- Made-up goods that only the market's contacts deal in.
	GhostPaint = {
		Name = "Ghost paint",
		Description = "Vanishes by morning, along with your wall.",
		MaxStack = 6,
		EquipSlot = "Hands",
		Category = "Goods",
		IsContraband = true,
		Look = {
			MeshId = "rbxassetid://15952512",
			TextureId = "rbxassetid://15952494",
			Scale = Vector3.one * 0.18,
			Size = Vector3.new(0.8, 1, 0.8),
		},
	},
	StormJar = {
		Name = "Storm jar",
		Description = "A tiny thunderstorm, sealed tight. Don't shake it.",
		MaxStack = 4,
		EquipSlot = "Hands",
		Category = "Goods",
		IsContraband = true,
		Look = {
			MeshId = "rbxassetid://20592589",
			TextureId = "rbxassetid://20601428",
			Scale = Vector3.one * 0.6,
			Size = Vector3.new(0.7, 1, 0.7),
		},
	},
	FallenSatellite = {
		Name = "Fallen satellite",
		Description = "It still beeps, and somebody wants it back.",
		MaxStack = 3,
		EquipSlot = "Hands",
		Category = "Goods",
		IsContraband = true,
		Look = {
			MeshId = "rbxassetid://88760425",
			TextureId = "rbxassetid://88760555",
			Scale = Vector3.one * 0.3,
			Size = Vector3.new(1.4, 0.5, 0.5),
		},
	},
	MoonGold = {
		Name = "Moon gold",
		Description = "Glows at night. Nobody will say where it's from.",
		MaxStack = 2,
		EquipSlot = "Hands",
		Category = "Goods",
		IsContraband = true,
		Look = {
			MeshId = "rbxassetid://24000971",
			TextureId = "rbxassetid://24000962",
			Scale = Vector3.one * 0.6,
			Size = Vector3.new(0.9, 0.8, 0.9),
		},
	},
} :: { [string]: Item? }

return Module

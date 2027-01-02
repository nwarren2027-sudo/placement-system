--!strict

const InventoryRules = require("../SystemPackage/InventoryRules")

export type Look = {
	MeshId: string,
	TextureId: string,
	Scale: Vector3,
	Size: Vector3,
	-- Where the hand grips the item, or how it is turned on the back.
	Hold: CFrame?,
	-- Shines from the item's front while it is held.
	HasLight: boolean?,
}
export type Item = InventoryRules.Item & { Description: string, Look: Look }

local Module = {}

Module.BagSlots = 12
Module.StorageSlots = 40

-- The keys are saved in profiles, so never rename or reuse one.
Module.Items = {
	Flashlight = {
		Name = "Flashlight",
		Description = "Lights up dark places. Click or tap to switch it.",
		MaxStack = 1,
		EquipSlot = "Hands",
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
		Look = {
			MeshId = "rbxassetid://6461426751",
			TextureId = "rbxassetid://6264206308",
			Scale = Vector3.one * 0.9,
			Size = Vector3.new(1.6, 2, 1.1),
			Hold = CFrame.Angles(0, math.pi, 0),
		},
	},
	WaterBottle = {
		Name = "Water",
		Description = "A cold bottle of water.",
		MaxStack = 10,
		EquipSlot = "Hands",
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
		Look = {
			MeshId = "rbxassetid://45021509",
			TextureId = "rbxassetid://45021236",
			Scale = Vector3.one * 0.8,
			Size = Vector3.new(1.6, 1.1, 0.5),
			Hold = CFrame.new(0, 0.5, 0),
		},
	},
} :: { [string]: Item? }

return Module

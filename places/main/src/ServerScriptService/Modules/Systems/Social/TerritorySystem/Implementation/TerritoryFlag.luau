--!strict

--[[
	The flag in the middle of a neighborhood, in the colors of who holds it, and the ring on
	the ground that people have to stand in.
]]

const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")

export type Flag = {
	Position: Vector3,
	Show: (emblem: string, color: Color3) -> (),
}

const RING_PARTS, RING_WIDTH, RING_HEIGHT = 28, 0.7, 0.12
const POLE_HEIGHT, POLE_WIDTH = 17, 0.5
const CLOTH_SIZE = Vector3.new(7.5, 4.6, 0.15)
const METAL_COLOR = Color3.fromRGB(196, 202, 206)
const STONE_COLOR = Color3.fromRGB(120, 124, 128)
const CAST_HEIGHT = 200

local Module = {}

local function findGround(place: Vector2): Vector3
	local from = Vector3.new(place.X, CAST_HEIGHT, place.Y)
	local result = workspace:Raycast(from, Vector3.yAxis * -CAST_HEIGHT * 2)
	return if result then result.Position else Vector3.new(place.X, 10, place.Y)
end

-- shortcut: made of parts because the library has no flag; swap in a model if one turns up.
function Module.build(name: string, place: Vector2, radius: number): Flag
	local ground = findGround(place)
	local model = Panel.create("Model", { Name = `{name} flag` }, workspace)
	local function addPart(partName: string, frame: CFrame, properties: { [string]: any }): Part
		local part = Panel.create("Part", {
			Name = partName,
			Anchored = true,
			TopSurface = Enum.SurfaceType.Smooth,
			BottomSurface = Enum.SurfaceType.Smooth,
			CFrame = CFrame.new(ground) * frame,
		}, model)
		for key, value in properties do
			part[key] = value
		end
		return part
	end
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	for step, width in { 4.4, 3 } do
		addPart("Base", CFrame.new(0, step * 0.5 - 0.25, 0) * upright, {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.5, width, width),
			Color = STONE_COLOR,
			Material = Enum.Material.Concrete,
		})
	end
	addPart("Pole", CFrame.new(0, POLE_HEIGHT / 2, 0) * upright, {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(POLE_HEIGHT, POLE_WIDTH, POLE_WIDTH),
		Color = METAL_COLOR,
		Material = Enum.Material.Metal,
	})
	addPart("Top", CFrame.new(0, POLE_HEIGHT, 0), {
		Shape = Enum.PartType.Ball,
		Size = Vector3.one,
		Color = Panel.MoneyColor,
		Material = Enum.Material.Metal,
	})
	local clothFrame =
		CFrame.new((CLOTH_SIZE.X + POLE_WIDTH) / 2, POLE_HEIGHT - 0.8 - CLOTH_SIZE.Y / 2, 0)
	local cloth = addPart("Cloth", clothFrame, {
		Size = CLOTH_SIZE,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	})
	local labels = {} :: { TextLabel }
	for _, side in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local face = Panel.create("SurfaceGui", {
			Face = side,
			SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
			PixelsPerStud = 22,
		}, cloth)
		table.insert(
			labels,
			Panel.createLabel({ Size = UDim2.fromScale(1, 1), TextSize = 80 }, face)
		)
	end
	local ring = {} :: { Part }
	local length = 2 * math.pi * radius / RING_PARTS
	for index = 1, RING_PARTS do
		local turn = CFrame.Angles(0, index * 2 * math.pi / RING_PARTS, 0)
		local part = addPart("Ring", turn * CFrame.new(0, RING_HEIGHT / 2, radius), {
			Size = Vector3.new(length * 0.8, RING_HEIGHT, RING_WIDTH),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		table.insert(ring, part)
	end
	return {
		Position = ground,
		Show = function(emblem, color)
			cloth.Color = color:Lerp(Color3.new(), 0.25)
			for _, label in labels do
				label.Text = emblem
			end
			for _, part in ring do
				part.Color = color
			end
		end,
	}
end

return Module

--!strict

--[[
	Puts buildings together from Roblox's Modular Building Kit (the Kit model
	beside this module). Pieces sit on a grid of CELL studs, and a floor is
	FLOOR studs tall. Every piece faces out along its X and runs along its -Z.
]]

const WorldArchitecture = require("./WorldArchitecture")
const WorldProps = require("./WorldProps")

type Site = WorldArchitecture.Site
export type Style = "A" | "B" | "C" | "D"
export type Look = {
	Wall: Color3,
	Ground: Color3,
	Trim: Color3,
	Accent: Color3,
	-- Smooth painted walls and clean trim in place of brick and worn stone.
	IsStucco: boolean?,
}
export type Spec = {
	Ground: Style | "E",
	Upper: Style | "E",
	-- Floors above the ground floor.
	Floors: number,
	-- Roll-up doors standing open along the front, beside the entrance.
	Garages: number,
	Look: Look,
	HasFireEscape: boolean?,
	HasBalconies: boolean?,
	Awning: ("AwningA" | "AwningB" | "AwningC")?,
}
export type Built = { DoorX: number, GarageXs: { number }, Top: number }
type Face = { Frame: CFrame, Length: number, IsFront: boolean, IsPlain: boolean }
type Opening = { At: number, Width: number }

const CELL, FLOOR = 7.5, 15
const DOORWAY, GARAGE_DOORWAY = 4.6, 11.4
const CEILING = 14
const PLASTER = Color3.fromRGB(224, 218, 206)
const TAR = Color3.fromRGB(74, 74, 76)

local box = WorldArchitecture.box

local Module = {}

Module.Cell = CELL
Module.Floor = FLOOR

--[[
	The part of a lot that a building can fill: whole pairs of cells, at the front,
	with at least this deep a yard behind.
]]
function Module.fitSite(lot: Site, yard: number): Site
	local site = table.clone(lot)
	site.Width = math.max(lot.Width // (CELL * 2), 2) * CELL * 2
	site.Depth = math.max((lot.Depth - yard) // (CELL * 2), 2) * CELL * 2
	site.Frame *= CFrame.new(0, 0, (site.Depth - lot.Depth) / 2)
	return site
end

local function place(site: Site, name: string, cframe: CFrame, look: Look, wall: Color3)
	local source = script.Parent.Kit:FindFirstChild(name)
	if not source then
		error(`Kit has no piece named {name}`)
	end
	for _, piece in source:GetChildren() do
		-- Doors stand open: their leaves are left out.
		if piece.Name == "Door" or piece.Name == "Rollup" or not piece:IsA("BasePart") then
			continue
		end
		local part = piece:Clone()
		part.CFrame = site.Frame * cframe * piece.CFrame
		if part.Name == "Wall" then
			part.Color = wall
		elseif part.Name == "Trim" then
			part.Color = look.Trim
		end
		if look.IsStucco and (part.Name == "Wall" or part.Name == "Trim") then
			local worn = part:FindFirstChildWhichIsA("SurfaceAppearance")
			if worn then
				worn:Destroy()
			end
			part.Material = Enum.Material.SmoothPlastic
		end
		part.Parent = site.Model
	end
end

-- Each face starts where the one before it ended, going around the building.
local function getFaces(site: Site): { Face }
	local x, z = site.Width / 2, site.Depth / 2
	local up = Vector3.yAxis
	local function face(start: Vector3, outward: Vector3, length: number, plain: boolean): Face
		return {
			Frame = CFrame.fromMatrix(start, outward, up, outward:Cross(up)),
			Length = length,
			IsFront = outward.Z < 0,
			IsPlain = plain,
		}
	end
	return {
		face(Vector3.new(x, 0, -z), -Vector3.zAxis, site.Width, false),
		face(Vector3.new(-x, 0, -z), -Vector3.xAxis, site.Depth, true),
		face(Vector3.new(-x, 0, z), Vector3.zAxis, site.Width, true),
		face(Vector3.new(x, 0, z), Vector3.xAxis, site.Depth, false),
	}
end

-- A visible lining stands in for the wall meshes, which have no collision.
local function lineWall(site: Site, face: Face, openings: { Opening }, color: Color3)
	const INSET, THICKNESS = 1.4, 0.6
	local at = INSET
	local function fill(to: number)
		if to - at > 0.2 then
			local wall =
				box(site, "RoomWall", Vector3.zero, Vector3.new(THICKNESS, CEILING, to - at), color)
			wall.CFrame = site.Frame * face.Frame * CFrame.new(-INSET, CEILING / 2, -(at + to) / 2)
		end
	end
	for _, opening in openings do
		fill(opening.At - opening.Width / 2)
		at = opening.At + opening.Width / 2
	end
	fill(face.Length - INSET)
end

local function buildGround(site: Site, spec: Spec, face: Face): { Opening }
	local look = spec.Look
	local openings = {}
	local slots = face.Length // (CELL * 2) - 1
	-- Keeps the door near the middle, with room for garages to the right of it.
	local doorSlot = slots // 2 + 1
	local garagesLeft = spec.Garages
	local style: string = if face.IsPlain then "E" else spec.Ground
	for slot = 1, slots do
		local start = CELL + (slot - 1) * CELL * 2
		local name = if style == "E" then "E_Wall15" else `{style}_Window15`
		if face.IsFront and slot == doorSlot then
			local doorStyle = if style == "E" then "A" else style
			name = `{doorStyle}_Door15`
			-- The two storefront styles have their door at one end of the glass.
			local isAtEnd = doorStyle == "B" or doorStyle == "C"
			local at = start + if isAtEnd then 3.25 else CELL
			table.insert(openings, { At = at, Width = DOORWAY })
		elseif face.IsFront and garagesLeft > 0 then
			garagesLeft -= 1
			name = "E_Garage15"
			table.insert(openings, { At = start + CELL, Width = GARAGE_DOORWAY })
		elseif face.IsFront and spec.Awning then
			local awning = face.Frame * CFrame.new(0, 0, -start)
			place(site, spec.Awning, awning, look, look.Accent)
		end
		place(site, name, face.Frame * CFrame.new(0, 0, -start), look, look.Ground)
	end
	local corner = face.Frame * CFrame.new(0, 0, -(face.Length - CELL))
	place(site, `{style}_Corner`, corner, look, look.Ground)
	lineWall(site, face, openings, PLASTER:Lerp(look.Wall, 0.2))
	return openings
end

-- One band of wall around the building, in the kit's Tall, Short, or Cap pieces.
local function buildBand(site: Site, spec: Spec, face: Face, y: number, band: string)
	local style: string = spec.Upper
	local wall = spec.Look.Wall
	local cells = face.Length // CELL - 2
	local wide = cells // 4
	local loose = cells - wide * 4
	local at = CELL
	local function add(size: string, cellCount: number)
		local spot = face.Frame * CFrame.new(0, y, -at)
		place(site, `{style}_{band}{size}`, spot, spec.Look, wall)
		at += cellCount * CELL
	end
	-- The narrow pieces go at the ends, so the front stays even.
	for _ = 1, loose // 2 do
		add("7", 1)
	end
	for _ = 1, wide do
		add("30", 4)
	end
	for _ = 1, loose - loose // 2 do
		add("7", 1)
	end
	add("Corner", 1)
end

local function addStairsAndBalconies(site: Site, spec: Spec, face: Face)
	if spec.HasBalconies then
		local start = (face.Length - CELL * 4) / 2
		for floor = 1, spec.Floors do
			local spot = face.Frame * CFrame.new(0, floor * FLOOR, -start)
			place(site, "Balcony", spot, spec.Look, spec.Look.Trim)
		end
	elseif spec.HasFireEscape then
		for floor = 1, spec.Floors do
			local name = if floor == 1 then "FireEscapeLower" else "FireEscapeUpper"
			local spot = face.Frame * CFrame.new(0, floor * FLOOR, -CELL)
			place(site, name, spot, spec.Look, spec.Look.Trim)
		end
	end
end

--[[
	Builds on a site from fitSite. The ground floor is a room with
	open doorways, and everything above it is closed.
]]
function Module.build(site: Site, spec: Spec): Built
	local top = FLOOR * (spec.Floors + 1)
	local built: Built = { DoorX = 0, GarageXs = {}, Top = top }
	for _, face in getFaces(site) do
		local openings = buildGround(site, spec, face)
		for _, opening in openings do
			local x = site.Width / 2 - opening.At
			if opening.Width == DOORWAY then
				built.DoorX = x
			else
				table.insert(built.GarageXs, x)
			end
		end
		local y = FLOOR
		while y < top do
			local isTall = top - y >= FLOOR * 3
			buildBand(site, spec, face, y, if isTall then "Tall" else "Short")
			y += if isTall then FLOOR * 3 else FLOOR
		end
		buildBand(site, spec, face, top, "Cap")
		if face.IsFront then
			addStairsAndBalconies(site, spec, face)
		end
	end
	const LINING = 1.7
	local clear = Vector3.new(site.Width - LINING * 2, CEILING, site.Depth - LINING * 2)
	WorldArchitecture.recordRoom(site, Vector3.zero, clear, built.DoorX)
	site.Model:SetAttribute("RoomGarageX", built.GarageXs[1])
	local size = Vector3.new(site.Width - 1.6, top - CEILING, site.Depth - 1.6)
	box(site, "UpperFloors", Vector3.new(0, (top + CEILING) / 2, 0), size, PLASTER)
	box(
		site,
		"RoofTop",
		Vector3.new(0, top + 0.1, 0),
		Vector3.new(site.Width - 1.2, 0.4, site.Depth - 1.2),
		TAR,
		Enum.Material.Asphalt
	)
	return built
end

--[[
	Stairhead, air conditioning, and either a water tank or a dish on the roof.
]]
function Module.dressRoof(site: Site, top: number, random: Random)
	local function put(name: string, x: number, z: number, turn: number)
		local spot = CFrame.new(x * site.Width, top + 0.3, z * site.Depth)
		WorldProps.place(name, site.Frame * spot * CFrame.Angles(0, turn, 0), site.Model)
	end
	put("RoofAccess", 0.24, 0.2, 0)
	put("RoofAC", -0.22, 0.2, 0)
	put(if random:NextNumber() < 0.3 then "WaterTower" else "SatDish", -0.26, -0.22, 0)
	put(if random:NextNumber() < 0.5 then "RoofVent" else "Skylight", 0.18, -0.2, 0)
end

--[[
	An empty billboard frame over the front edge of a roof. Its face is 0.8 studs
	behind where a 28 by 13 sign board fits.
]]
function Module.addBillboard(site: Site, spec: Spec, top: number)
	local spot = CFrame.new(10, top + 0.2, -site.Depth / 2 + 6.4)
	place(site, "Billboard", spot, spec.Look, spec.Look.Accent)
end

return Module

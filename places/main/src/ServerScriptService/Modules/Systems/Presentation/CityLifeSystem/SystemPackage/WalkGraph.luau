--!strict

-- Where people can walk along the map's streets: both sidewalks, around the corners, and
-- across the streets that cut them. Heights are left at 0.

export type Node = { Position: Vector3, Links: { Node } }

const STEP = 10
-- Sidewalks of two streets that come this close at a corner are one.
const CORNER_DISTANCE = 15
-- The widest street to walk across, and how far its lanes keep people away.
const MAX_CROSSING, CURB = 90, 1
const CELL = 64

local Module = {}

type Segment = { From: Vector2, To: Vector2, Half: number }

local function forCells(low: Vector2, high: Vector2, visit: (key: string) -> ())
	for x = low.X // CELL, high.X // CELL do
		for y = low.Y // CELL, high.Y // CELL do
			visit(`{x},{y}`)
		end
	end
end

local function getDistance(segment: Segment, point: Vector2): number
	local along = segment.To - segment.From
	local share = math.clamp((point - segment.From):Dot(along) / along:Dot(along), 0, 1)
	return (segment.From + along * share - point).Magnitude
end

local function link(a: Node, b: Node)
	table.insert(a.Links, b)
	table.insert(b.Links, a)
end

--[[
	Each line is a street: its width, then x, z, x, z. Sidewalks holds how far from the
	middle people walk, by width. Lines of other widths have no sidewalk.
]]
function Module.build(lines: { { number } }, sidewalks: { [number]: number? }): { Node }
	local streets = {} :: { [string]: { Segment }? }
	local function forSegments(line: { number }, visit: (segment: Segment) -> ())
		for index = 2, #line - 3, 2 do
			local from = Vector2.new(line[index], line[index + 1])
			local to = Vector2.new(line[index + 2], line[index + 3])
			if from ~= to then
				visit({ From = from, To = to, Half = line[1] / 2 })
			end
		end
	end
	for _, line in lines do
		if not sidewalks[line[1]] then
			continue
		end
		forSegments(line, function(segment)
			local reach = Vector2.one * (segment.Half + CURB)
			local low = segment.From:Min(segment.To) - reach
			forCells(low, segment.From:Max(segment.To) + reach, function(key)
				local cell = streets[key] or {}
				table.insert(cell, segment)
				streets[key] = cell
			end)
		end)
	end
	local function isOnStreet(point: Vector2): boolean
		for _, segment in streets[`{point.X // CELL},{point.Y // CELL}`] or {} :: { Segment } do
			if getDistance(segment, point) < segment.Half + CURB then
				return true
			end
		end
		return false
	end

	local nodes, ends = {} :: { Node }, {} :: { Node }
	local runs = {} :: { [Node]: number? }
	local runCount = 0
	for _, line in lines do
		local offset = sidewalks[line[1]]
		if not offset then
			continue
		end
		for _, side in { -1, 1 } do
			local last = nil :: Node?
			local isCut = true
			forSegments(line, function(segment)
				local along = segment.To - segment.From
				local direction = along.Unit
				local out = Vector2.new(-direction.Y, direction.X) * offset * side
				local count = math.max(1, math.round(along.Magnitude / STEP))
				for step = 0, count - 1 do
					local place = segment.From + along * step / count + out
					if isOnStreet(place) then
						if last and not isCut then
							table.insert(ends, last)
						end
						isCut = true
						continue
					end
					local node: Node = { Position = Vector3.new(place.X, 0, place.Y), Links = {} }
					if isCut then
						runCount += 1
						table.insert(ends, node)
					end
					if last and (node.Position - last.Position).Magnitude <= MAX_CROSSING then
						link(last, node)
					end
					runs[node] = runCount
					table.insert(nodes, node)
					last, isCut = node, false
				end
			end)
			if last and not isCut then
				table.insert(ends, last)
			end
		end
	end

	local cells = {} :: { [string]: { Node }? }
	for _, node in nodes do
		local key = `{node.Position.X // CELL},{node.Position.Z // CELL}`
		local cell = cells[key] or {}
		table.insert(cell, node)
		cells[key] = cell
	end
	for _, node in ends do
		local nearest, nearestDistance = nil :: Node?, CORNER_DISTANCE
		local place = Vector2.new(node.Position.X, node.Position.Z)
		local reach = Vector2.one * CORNER_DISTANCE
		forCells(place - reach, place + reach, function(key)
			for _, other in cells[key] or {} :: { Node } do
				local distance = (other.Position - node.Position).Magnitude
				if runs[other] ~= runs[node] and distance < nearestDistance then
					nearest, nearestDistance = other, distance
				end
			end
		end)
		if nearest and not table.find(node.Links, nearest) then
			link(node, nearest)
		end
	end
	return nodes
end

return Module

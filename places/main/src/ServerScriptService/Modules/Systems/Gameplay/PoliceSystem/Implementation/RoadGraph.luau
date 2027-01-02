--!strict

-- Finds the way from place to place along the map's roads, in the right-hand lane.

export type Node = {
	Position: Vector3,
	-- From the middle of the road to the middle of a lane.
	Lane: number,
	Links: { Node },
}

const STEP = 30
-- Roads that come this close to each other at the same height meet there.
const JOIN_DISTANCE, JOIN_HEIGHT = 32, 5
-- A road that seems to jump up is passing under a bridge, for at most this many points.
const MAX_SLOPE_HEIGHT, MAX_COVERED = 10, 4
const FLAT = Vector3.new(1, 0, 1)

local Module = {}

local function link(a: Node, b: Node)
	table.insert(a.Links, b)
	table.insert(b.Links, a)
end

--[[
	Each line is a road: its width, then x, z, x, z. getHeight is for the ground there, or
	nil where nothing can drive.
]]
function Module.build(lines: { { number } }, getHeight: (x: number, z: number) -> number?): { Node }
	local nodes = {} :: { Node }
	-- The nodes of the roads before this one, by the square of the map they are in.
	local cells = {} :: { [string]: { Node }? }
	for _, line in lines do
		local last = nil :: Node?
		local others = #nodes
		local covered = 0
		local function add(place: Vector2, direction: Vector2)
			-- From the lanes, since the middle can have a gap, or palms.
			local side = Vector2.new(-direction.Y, direction.X) * line[1] / 4
			local left, right = place - side, place + side
			local leftHeight = getHeight(left.X, left.Y)
			local rightHeight = getHeight(right.X, right.Y)
			if not leftHeight or not rightHeight then
				last = nil
				return
			end
			local height = math.min(leftHeight, rightHeight)
			if last and height - last.Position.Y > MAX_SLOPE_HEIGHT and covered < MAX_COVERED then
				height = last.Position.Y
				covered += 1
			else
				covered = 0
			end
			local node: Node = {
				Position = Vector3.new(place.X, height, place.Y),
				Lane = line[1] / 4,
				Links = {},
			}
			if last then
				link(last, node)
			end
			local cellX, cellZ = place.X // JOIN_DISTANCE, place.Y // JOIN_DISTANCE
			for x = cellX - 1, cellX + 1 do
				for z = cellZ - 1, cellZ + 1 do
					for _, other in cells[`{x},{z}`] or {} :: { Node } do
						local offset = other.Position - node.Position
						if
							(offset * FLAT).Magnitude <= JOIN_DISTANCE
							and math.abs(offset.Y) <= JOIN_HEIGHT
						then
							link(other, node)
						end
					end
				end
			end
			table.insert(nodes, node)
			last = node
		end
		for index = 2, #line - 3, 2 do
			local from = Vector2.new(line[index], line[index + 1])
			local to = Vector2.new(line[index + 2], line[index + 3])
			if from == to then
				continue
			end
			local count = math.max(1, math.round((to - from).Magnitude / STEP))
			for step = if index == 2 then 0 else 1, count do
				add(from:Lerp(to, step / count), (to - from).Unit)
			end
		end
		for index = others + 1, #nodes do
			local node = nodes[index]
			local key = `{node.Position.X // JOIN_DISTANCE},{node.Position.Z // JOIN_DISTANCE}`
			local cell = cells[key] or {}
			table.insert(cell, node)
			cells[key] = cell
		end
	end
	return nodes
end

-- Where to drive from this node toward another place.
function Module.getLanePosition(node: Node, toward: Vector3): Vector3
	local offset = (toward - node.Position) * FLAT
	if offset.Magnitude < 0.1 then
		return node.Position
	end
	local direction = offset.Unit
	return node.Position + Vector3.new(-direction.Z, 0, direction.X) * node.Lane
end

function Module.findNearest(nodes: { Node }, place: Vector3): Node?
	local best, bestDistance = nil :: Node?, math.huge
	for _, node in nodes do
		-- Height counts for more, so that someone under a bridge isn't on it.
		local distance = ((node.Position - place) * Vector3.new(1, 3, 1)).Magnitude
		if distance < bestDistance then
			best, bestDistance = node, distance
		end
	end
	return best
end

-- The shortest way between the nodes closest to these places, or nil when none joins them.
function Module.findRoute(nodes: { Node }, from: Vector3, to: Vector3): { Vector3 }?
	local start, goal = Module.findNearest(nodes, from), Module.findNearest(nodes, to)
	if not start or not goal then
		return nil
	end
	local costs = { [start] = 0 } :: { [Node]: number? }
	local previous = {} :: { [Node]: Node? }
	local open = { [start] = true } :: { [Node]: boolean? }
	while true do
		local current, lowest = nil :: Node?, math.huge
		for node in open :: { [Node]: boolean } do
			local total = (costs[node] :: number) + (goal.Position - node.Position).Magnitude
			if total < lowest then
				current, lowest = node, total
			end
		end
		if not current then
			return nil
		elseif current == goal then
			break
		end
		open[current] = nil
		for _, other in current.Links do
			local cost = (costs[current] :: number) + (other.Position - current.Position).Magnitude
			if cost < (costs[other] or math.huge) then
				costs[other], previous[other], open[other] = cost, current, true
			end
		end
	end
	local route = {} :: { Vector3 }
	local node, nextPosition = goal :: Node?, to
	while node do
		table.insert(route, 1, Module.getLanePosition(node, nextPosition))
		nextPosition = node.Position
		node = previous[node]
	end
	return route
end

return Module

--!strict

--[[
	The arithmetic behind the map. Land is a closed line of x, z, x, z after one number
	for the width of its sand. Positions are Vector2s of world X and Z.
]]

export type District = { Name: string, X: number, Z: number, Radius: number }
export type MapData = {
	Land: { { number } },
	LandNames: { string },
	Water: { { number } },
	Roads: { { number } },
	Districts: { District },
	Places: { { Name: string, Kind: string, X: number, Z: number } },
}
-- Heading is the direction at the top of the map, in radians clockwise from north (-Z).
export type View = { Center: Vector2, Span: number, Aspect: number, Heading: number }

const Module = {}

-- Where a closed line crosses an east-west line, from west to east.
function Module.getCrossings(line: { number }, z: number): { number }
	local crossings = {}
	local last = #line
	for index = 2, #line, 2 do
		local x, pointZ = line[index], line[index + 1]
		local lastX, lastZ = line[last - 1], line[last]
		if (pointZ > z) ~= (lastZ > z) then
			table.insert(crossings, x + (z - pointZ) / (lastZ - pointZ) * (lastX - x))
		end
		last = index + 1
	end
	table.sort(crossings)
	return crossings
end

local function isInside(line: { number }, position: Vector2): boolean
	local isIn = false
	for _, x in Module.getCrossings(line, position.Y) do
		if x < position.X then
			isIn = not isIn
		end
	end
	return isIn
end

-- The island or the mainland district at a position, or nil over the water.
function Module.getAreaName(data: MapData, position: Vector2): string?
	for index, land in data.Land do
		if isInside(land, position) then
			if data.LandNames[index] ~= "" then
				return data.LandNames[index]
			end
			local nearest, nearestGap = nil :: string?, math.huge
			for _, district in data.Districts do
				local gap = (position - Vector2.new(district.X, district.Z)).Magnitude
					- district.Radius
				if gap < nearestGap then
					nearest, nearestGap = district.Name, gap
				end
			end
			return nearest
		end
	end
	return nil
end

--[[
	Cuts a district up between centers, each place going to the nearest one. Returns strips
	that run from west to east, as the x and z of their middle and their width.
]]
function Module.getStripsAsync(
	data: MapData,
	district: string,
	centers: { [string]: Vector2 },
	step: number
): { [string]: { { number } } }
	local strips = {} :: { [string]: { { number } } }
	local lowest, highest = Vector2.one * math.huge, Vector2.one * -math.huge
	for _, entry in data.Districts do
		if entry.Name == district then
			-- Past its circle, a district goes on until another one is closer.
			local middle, reach = Vector2.new(entry.X, entry.Z), Vector2.one * entry.Radius * 1.5
			lowest, highest = lowest:Min(middle - reach), highest:Max(middle + reach)
		end
	end
	for id in centers do
		strips[id] = {}
	end
	for z = lowest.Y + step / 2, highest.Y, step do
		local owner, start = nil :: string?, 0
		for x = lowest.X, highest.X + step, step do
			local position = Vector2.new(x + step / 2, z)
			local nearest, nearestDistance = nil :: string?, math.huge
			if x < highest.X and Module.getAreaName(data, position) == district then
				for id, center in centers do
					local distance = (center - position).Magnitude
					if distance < nearestDistance then
						nearest, nearestDistance = id, distance
					end
				end
			end
			if nearest ~= owner then
				if owner then
					table.insert(strips[owner], { (start + x) / 2, z, x - start })
				end
				owner, start = nearest, x
			end
		end
		task.wait()
	end
	return strips
end

-- Where a position falls on the map, from (0, 0) at its top left to (1, 1).
function Module.toScreen(view: View, position: Vector2): Vector2
	local offset = (position - view.Center) / view.Span
	local sin, cos = math.sin(view.Heading), math.cos(view.Heading)
	local right = offset.X * cos + offset.Y * sin
	local down = -offset.X * sin + offset.Y * cos
	return Vector2.new(0.5 + right / view.Aspect, 0.5 + down)
end

-- The position under a point of the map. The opposite of toScreen.
function Module.toWorld(view: View, point: Vector2): Vector2
	local right, down = (point.X - 0.5) * view.Aspect, point.Y - 0.5
	local sin, cos = math.sin(view.Heading), math.cos(view.Heading)
	local offset = Vector2.new(right * cos - down * sin, right * sin + down * cos)
	return view.Center + offset * view.Span
end

-- Moves a point outside the map to its edge, toward the same direction.
function Module.clampToEdge(point: Vector2, margin: number): Vector2
	local offset = point - Vector2.new(0.5, 0.5)
	local reach = math.max(math.abs(offset.X), math.abs(offset.Y))
	local limit = 0.5 - margin
	return if reach > limit then Vector2.new(0.5, 0.5) + offset * (limit / reach) else point
end

return Module

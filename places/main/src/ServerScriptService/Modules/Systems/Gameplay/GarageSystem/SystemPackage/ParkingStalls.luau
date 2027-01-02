--!strict

-- Room for the longest car, from just above the ground.
const CAR_ROOM = Vector3.new(8.5, 4, 19.5)
-- As WorldRoads.buildParkingLot draws the stalls.
const STALL_WIDTH, STALL_DEPTH, LOT_EDGE = 11, 20, 6
const DRIVEWAY_ROOM = 24

local Module = {}

-- Whether a car fits at a place on the ground.
function Module.isFree(frame: CFrame): boolean
	local middle = frame * CFrame.new(0, CAR_ROOM.Y / 2 + 0.5, 0)
	return #workspace:GetPartBoundsInBox(middle, CAR_ROOM) == 0
end

-- The closest empty stall, with the car's front toward the middle of the lot.
function Module.find(lot: Instance, near: Vector3): CFrame?
	local surface = lot:FindFirstChild("Surface")
	local driveway = lot:FindFirstChild("Driveway")
	if not surface or not surface:IsA("BasePart") or not driveway then
		return nil
	end
	local size = surface.Size
	local driveSide =
		math.sign(surface.CFrame:PointToObjectSpace((driveway :: BasePart).Position).X)
	local best, bestDistance = nil :: CFrame?, math.huge
	for along = -size.Z / 2 + LOT_EDGE + STALL_WIDTH / 2, size.Z / 2 - LOT_EDGE, STALL_WIDTH do
		for _, side in { -1, 1 } do
			if side == driveSide and math.abs(along) < DRIVEWAY_ROOM then
				continue
			end
			local place = Vector3.new(side * (size.X - STALL_DEPTH) / 2, size.Y / 2, along)
			local position = surface.CFrame:PointToWorldSpace(place)
			local frame = CFrame.lookAlong(position, surface.CFrame.RightVector * -side)
			local distance = (position - near).Magnitude
			if distance < bestDistance and Module.isFree(frame) then
				best, bestDistance = frame, distance
			end
		end
	end
	return best
end

return Module

--!strict

--[[
	Makes the finished map cheaper to load and draw, without changing how it looks up
	close: no physics on things nobody can touch, shadows only from things big enough to
	notice, and roads and bridges that are always loaded.
]]

const SMALL = 5
-- Left inside store models by their makers. Nothing on an anchored map uses them.
const LEFTOVERS = {
	ClickDetector = true,
	StringValue = true,
	Vector3Value = true,
	WeldConstraint = true,
	WrapLayer = true,
} :: { [string]: boolean? }

local Module = {}

local function tunePart(part: BasePart)
	part.CanTouch = false
	if math.max(part.Size.X, part.Size.Y, part.Size.Z) < SMALL then
		part.CastShadow = false
	end
	local shaped = if part:IsA("MeshPart") or part:IsA("PartOperation") then part :: any else nil
	if shaped then
		shaped.RenderFidelity = Enum.RenderFidelity.Automatic
	end
	if part.CanCollide then
		return
	end
	part.CanQuery = false
	if shaped then
		shaped.CollisionFidelity = Enum.CollisionFidelity.Box
	end
end

--[[
	Run it last of all: steps before it find things by touching them. It needs the
	command bar's permissions to change collision shapes.
]]
function Module.buildAsync(root: Instance, transport: Instance)
	for index, item in root:GetDescendants() do
		if index % 2000 == 0 then
			task.wait()
		end
		if item:IsA("BasePart") then
			tunePart(item)
		elseif LEFTOVERS[item.ClassName] then
			item:Destroy()
		end
	end
	for _, item in transport:GetDescendants() do
		if item:IsA("Model") and not item:FindFirstAncestorOfClass("Model") then
			item.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		end
	end
end

return Module

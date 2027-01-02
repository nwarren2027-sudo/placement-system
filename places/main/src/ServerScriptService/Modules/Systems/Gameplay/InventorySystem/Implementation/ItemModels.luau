--!strict

const ItemCatalog = require("./ItemCatalog")

local Module = {}

--[[
	Makes the part that shows an item. It is not anchored and nothing bumps into it.
]]
function Module.create(id: string): Part
	local item = ItemCatalog.Items[id]
	if not item then
		error(`no item has the id {id}`)
	end
	local part = Instance.new("Part")
	part.Name = id
	part.Size = item.Look.Size
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	-- A mesh by id needs no model file, and those can't go in the public repository.
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = item.Look.MeshId
	mesh.TextureId = item.Look.TextureId
	mesh.Scale = item.Look.Scale
	mesh.Parent = part
	return part
end

-- Shows a picture of the item inside a GUI object.
function Module.createView(id: string, size: UDim2, parent: Instance)
	local view = Instance.new("ViewportFrame")
	view.Size = size
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(190, 190, 190)
	local part = Module.create(id)
	part.Parent = view
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local distance = part.Size.Magnitude * 1.9
	camera.CFrame = CFrame.lookAt(Vector3.new(0.8, 0.45, 0.6).Unit * distance, Vector3.zero)
	camera.Parent = view
	view.CurrentCamera = camera
	view.Parent = parent
end

return Module

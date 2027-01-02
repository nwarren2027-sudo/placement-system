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

return Module

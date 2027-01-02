--!strict

const SoundService = game:GetService("SoundService")

const AmbienceCatalog = require("./AmbienceCatalog")

local Module = {}

-- The server makes it, so that sounds in the world can be in it too.
function Module:Init()
	local group = Instance.new("SoundGroup")
	group.Name = AmbienceCatalog.GroupName
	group.Volume = 1
	group.Parent = SoundService
end

return Module

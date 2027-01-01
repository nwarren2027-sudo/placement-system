--!strict

const SkylineClientService = require("../SystemPackage/SkylineClientService")

-- Well inside the 1,024 studs that streaming loads, so the two overlap.
const SHOW_BEYOND = 750

local Module = {}

function Module:Init()
	SkylineClientService:RegisterShellTag("SkylineShell", SHOW_BEYOND)
end

return Module

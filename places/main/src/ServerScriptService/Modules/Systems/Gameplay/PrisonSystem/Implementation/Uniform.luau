--!strict

const PrisonCatalog = require("./PrisonCatalog")

-- What the character wore before, kept inside it.
const OWN_LOOK = "OwnLook"

local Module = {}

local function getHumanoid(character: Model): Humanoid?
	return character:FindFirstChildOfClass("Humanoid")
end

-- Puts the jumpsuit on over the player's own look, once for each character.
function Module.wearAsync(character: Model)
	local humanoid = getHumanoid(character)
	if not humanoid or character:FindFirstChild(OWN_LOOK) then
		return
	end
	local own = humanoid:GetAppliedDescription()
	own.Name = OWN_LOOK
	own.Parent = character
	local look = own:Clone()
	look.BackAccessory, look.FrontAccessory = "", ""
	look.ShouldersAccessory, look.WaistAccessory = "", ""
	-- Replaces all layered clothes, and keeps hair and hats.
	look:SetAccessories({
		{
			AssetId = PrisonCatalog.Jumpsuit,
			AccessoryType = Enum.AccessoryType.Jacket,
			IsLayered = true,
			Order = 1,
		},
	}, false)
	-- Fails when Roblox's servers don't answer, or the character is gone by then.
	local isDressed = pcall(function()
		humanoid:ApplyDescriptionAsync(look)
	end)
	if not isDressed then
		return
	end
	for _, accessory in humanoid:GetAccessories() do
		local handle = accessory:FindFirstChild("Handle")
		if accessory.AccessoryType ~= Enum.AccessoryType.Jacket or not handle then
			continue
		end
		if handle:IsA("MeshPart") then
			for _, item in handle:GetChildren() do
				if item:IsA("SurfaceAppearance") then
					item:Destroy()
				end
			end
			handle.TextureID = ""
			handle.Color = PrisonCatalog.JumpsuitColor
		end
	end
end

-- Gives the player their own look back.
function Module.removeAsync(character: Model)
	local humanoid, own = getHumanoid(character), character:FindFirstChild(OWN_LOOK)
	if humanoid and own and own:IsA("HumanoidDescription") then
		own.Parent = nil
		pcall(function()
			humanoid:ApplyDescriptionAsync(own)
		end)
	end
end

return Module

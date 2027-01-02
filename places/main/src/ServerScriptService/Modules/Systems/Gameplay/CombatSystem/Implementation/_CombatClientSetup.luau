--!strict

const Players = game:GetService("Players")

const CombatCatalog = require("./CombatCatalog")
const CombatClientService = require("../SystemPackage/CombatClientService")

local Module = {}

local function onCharacterAdded(character: Model)
	local function onChildAdded(child: Instance)
		if child:IsA("Tool") and CombatCatalog.Attacks[child:GetAttribute("Item") :: string] then
			child.Activated:Connect(function()
				CombatClientService:Swing()
			end)
		end
	end
	character.ChildAdded:Connect(onChildAdded)
	for _, child in character:GetChildren() do
		onChildAdded(child)
	end
end

function Module:Init()
	CombatClientService:Enable(function(character)
		local tool = character:FindFirstChildOfClass("Tool")
		local item = tool and tool:GetAttribute("Item") :: string?
		return CombatCatalog.Attacks[item or ""] or CombatCatalog.Fists
	end, CombatCatalog.Sounds)
	local me = Players.LocalPlayer
	me.CharacterAdded:Connect(onCharacterAdded)
	if me.Character then
		onCharacterAdded(me.Character)
	end
end

return Module

--!strict

const CollectionService = game:GetService("CollectionService")
const Players = game:GetService("Players")

const InteractionNetwork = require("./InteractionNetwork")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")

export type Definition = {
	ActionText: string,
	-- A target's own ActionText and ObjectText attributes are shown instead when it has them.
	ObjectText: string,
	-- In studs, from the middle of the player to the middle of the target.
	MaxDistance: number,
	-- Returns false and the reason to show when this player may not use the target.
	CanUse: ((player: Player, target: PVInstance) -> (boolean, string?))?,
	-- May return a message to show the player.
	Use: (player: Player, target: PVInstance) -> string?,
}

-- An interactable is anything in Workspace with this tag, and its kind in this attribute.
const TAG = "Interactable"
const KIND_ATTRIBUTE = "Interaction"
const PROMPT_NAME = "InteractionPrompt"
-- Set while nobody can use the target, to what its button says instead.
const CLOSED_ATTRIBUTE = "ClosedText"
-- The player keeps moving while their request travels to the server.
const DISTANCE_SLACK = 4
const COOLDOWN = 0.25

local Module = {}

local definitions = {} :: { [string]: Definition? }
local lastUses = {} :: { [Player]: number? }

local function getDefinition(target: Instance): Definition?
	local kind = target:GetAttribute(KIND_ATTRIBUTE)
	-- A destroyed target keeps its tag, and two players can use one in the same frame.
	local isUsable = target.Parent ~= nil and CollectionService:HasTag(target, TAG)
	if typeof(kind) ~= "string" or not isUsable then
		return nil
	end
	return definitions[kind]
end

local function getActionText(target: Instance, definition: Definition): string
	return (target:GetAttribute(CLOSED_ATTRIBUTE) :: string?)
		or (target:GetAttribute("ActionText") :: string?)
		or definition.ActionText
end

local function addPrompt(target: Instance)
	local definition = getDefinition(target)
	local holder = if target:IsA("Model")
		then target:FindFirstChildWhichIsA("BasePart", true)
		else target
	if not definition or not holder or not target:IsA("PVInstance") then
		warn(`[Interaction] {target:GetFullName()} has no registered kind or no part`)
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = PROMPT_NAME
	attachment.Parent = holder
	-- Most models pivot at their base, where a prompt would be hidden by the player's own legs.
	local lift = if target:IsA("Model") then math.min(target:GetExtentsSize().Y / 2, 3) else 0
	attachment.WorldPosition = target:GetPivot().Position + Vector3.yAxis * lift
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = getActionText(target, definition)
	prompt.ObjectText = (target:GetAttribute("ObjectText") :: string?) or definition.ObjectText
	prompt.MaxActivationDistance = definition.MaxDistance
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.RequiresLineOfSight = false
	-- The client draws these itself.
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Parent = attachment
	prompt.Triggered:Connect(function(player)
		local _, message = Module:TryUse(player, target)
		if message then
			Module:Notify(player, message)
		end
	end)
end

--[[
	Adds a kind of interaction. Call it from a setup's Init: prompts are made once
	every Init has run.
]]
function Module:Register(kind: string, definition: Definition)
	definitions[kind] = definition
end

--[[
	Uses the target for the player if every check passes. Returns whether it was
	used, and a message for the player when there is one. Nothing the client says
	is trusted: a changed client can fire any prompt from anywhere.
]]
function Module:TryUse(player: Player, target: PVInstance): (boolean, string?)
	local definition = getDefinition(target)
	local position = Reach.getPosition(player)
	if not definition or not position then
		return false, nil
	end
	local now = os.clock()
	if now - (lastUses[player] or -math.huge) < COOLDOWN then
		return false, nil
	end
	lastUses[player] = now
	local distance = (position - target:GetPivot().Position).Magnitude
	if distance > definition.MaxDistance + DISTANCE_SLACK then
		return false, "You're too far away."
	end
	local closedText = target:GetAttribute(CLOSED_ATTRIBUTE)
	if typeof(closedText) == "string" then
		return false, `{closedText}.`
	end
	if definition.CanUse then
		local isAllowed, reason = definition.CanUse(player, target)
		if not isAllowed then
			return false, reason or "You can't use this."
		end
	end
	return true, definition.Use(player, target)
end

function Module:SetActionText(target: Instance, text: string)
	local prompt = target:FindFirstChild(PROMPT_NAME, true)
	prompt = prompt and prompt:FindFirstChildOfClass("ProximityPrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.ActionText = text
	end
end

-- Keeps everyone from using the target, and says why on its button. Nil opens it again.
function Module:SetClosed(target: Instance, text: string?)
	target:SetAttribute(CLOSED_ATTRIBUTE, text)
	local definition = getDefinition(target)
	if definition then
		Module:SetActionText(target, getActionText(target, definition))
	end
end

function Module:GetTargets(kind: string): { PVInstance }
	local targets = {}
	for _, target in CollectionService:GetTagged(TAG) do
		if target:GetAttribute(KIND_ATTRIBUTE) == kind and target:IsA("PVInstance") then
			table.insert(targets, target)
		end
	end
	return targets
end

function Module:Notify(player: Player, message: string)
	InteractionNetwork.Notice:FireClient(player, message)
end

function Module:Start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(addPrompt)
	for _, target in CollectionService:GetTagged(TAG) do
		addPrompt(target)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastUses[player] = nil
	end)
end

return Module

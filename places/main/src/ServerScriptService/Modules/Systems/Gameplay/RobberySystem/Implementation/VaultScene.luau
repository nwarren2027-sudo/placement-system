--!strict

--[[
	A bank's vault: a door that slides open, the computers that open it, and the cash
	inside. Everything but the door is made for one robbery and then removed.
]]

const CollectionService = game:GetService("CollectionService")
const Debris = game:GetService("Debris")
const Players = game:GetService("Players")

const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")

type Vault = {
	Bank: Model,
	Door: Model,
	OpenFrame: CFrame,
	ClosedFrame: CFrame,
	Room: BasePart,
	Spots: Folder?,
	-- Goes up each time the scene changes, so that old delays do nothing.
	Ticket: number,
}

-- The map has the door standing open beside the doorway.
const DOOR_SLIDE = CFrame.new(7.2, 0, 0)
const SLIDE_SECONDS, SLIDE_STEPS = 2, 20
-- From the Pro Sound Effects library on Roblox.
const DOOR_SOUND, DOOR_SOUND_SECONDS = "rbxassetid://9114883030", 6
const CLOSE_SECONDS = 15
const MAX_SWITCHES = 4
-- Computers deeper than this, from the door, are in a back office.
const LOBBY_DEPTH = 8
-- Roblox's own "Backpack of Cash".
const CASH_MESH, CASH_TEXTURE = "rbxassetid://11114893349", "rbxassetid://11114893486"
const CASH_SPACING, CASH_MARGIN = 3, 3.5
const PLAYER_SIZE = Vector3.new(3, 5, 3)

local Module = {}

local vaults = {} :: { [string]: Vault? }
local random = Random.new()

local function findRoom(bank: Model): BasePart?
	for _, zone in bank:GetDescendants() do
		if zone.Name == "RoomZone" and zone:IsA("BasePart") then
			for _, value in zone:GetAttributes() do
				if value == "Vault" then
					return zone
				end
			end
		end
	end
	return nil
end

-- Closes the vault this door belongs to. Returns the name of the bank.
function Module.add(door: Model): string?
	local bank = door:FindFirstAncestorWhichIsA("Model")
	while bank and not findRoom(bank) do
		bank = bank:FindFirstAncestorWhichIsA("Model")
	end
	local room = bank and findRoom(bank)
	if not bank or not room then
		return nil
	end
	local openFrame = door:GetPivot()
	local vault: Vault = {
		Bank = bank,
		Door = door,
		OpenFrame = openFrame,
		ClosedFrame = openFrame * DOOR_SLIDE,
		Room = room,
		Ticket = 0,
	}
	vaults[bank.Name] = vault
	door:PivotTo(vault.ClosedFrame)
	return bank.Name
end

local function createSpot(
	vault: Vault,
	kind: string,
	index: number,
	name: string,
	frame: CFrame
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Size = Vector3.one * 2
	part.CFrame = frame
	part:SetAttribute("Interaction", kind)
	part:SetAttribute("Bank", vault.Bank.Name)
	part:SetAttribute("Index", index)
	part.Parent = vault.Spots
	return part
end

local function addSwitches(vault: Vault)
	local computers = {} :: { { Model: Model, Distance: number } }
	for _, item in vault.Bank:GetDescendants() do
		if item.Name == "Computer" and item:IsA("Model") then
			local offset = vault.ClosedFrame:PointToObjectSpace(item:GetPivot().Position)
			if offset.Z < LOBBY_DEPTH then
				table.insert(computers, { Model = item, Distance = offset.Magnitude })
			end
		end
	end
	table.sort(computers, function(first, second)
		return first.Distance < second.Distance
	end)
	for index = 1, math.min(#computers, MAX_SWITCHES) do
		local computer = computers[index].Model
		local frame = CFrame.new((computer:GetBoundingBox()).Position)
		local spot = createSpot(vault, "VaultSwitch", index, "VaultSwitch", frame)
		spot.Transparency = 1
		local highlight = Instance.new("Highlight")
		highlight.Adornee = computer
		highlight.FillColor = Color3.fromHex("39D6C7")
		highlight.FillTransparency = 0.5
		highlight.Parent = spot
		CollectionService:AddTag(spot, "Interactable")
	end
end

local function addCash(vault: Vault, count: number)
	local room = vault.Room
	local params = OverlapParams.new()
	params.FilterDescendantsInstances = { room }
	local width, depth = room.Size.X / 2 - CASH_MARGIN, room.Size.Z / 2 - CASH_MARGIN
	local frames = {} :: { CFrame }
	for x = -width, width, CASH_SPACING do
		for z = -depth, depth, CASH_SPACING do
			local frame = room.CFrame * CFrame.new(x, 1.3 - room.Size.Y / 2, z)
			if #workspace:GetPartBoundsInBox(frame, Vector3.new(2, 1.6, 2), params) == 0 then
				table.insert(frames, frame)
			end
		end
	end
	random:Shuffle(frames)
	for index = 1, count do
		local frame = frames[(index - 1) % #frames + 1]
			* CFrame.Angles(0, random:NextNumber(0, 2 * math.pi), 0)
		local bag = createSpot(vault, "VaultCash", index, "Cash", frame)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.FileMesh
		mesh.MeshId = CASH_MESH
		mesh.TextureId = CASH_TEXTURE
		mesh.Scale = Vector3.one * 1.1
		mesh.Parent = bag
		CollectionService:AddTag(bag, "Interactable")
	end
end

local function slideAsync(vault: Vault, goal: CFrame)
	local sound = Instance.new("Sound")
	sound.SoundId = DOOR_SOUND
	sound.RollOffMaxDistance = 150
	sound.Parent = vault.Door:FindFirstChildWhichIsA("BasePart", true)
	sound:Play()
	Debris:AddItem(sound, DOOR_SOUND_SECONDS)
	local ticket, from = vault.Ticket, vault.Door:GetPivot()
	for step = 1, SLIDE_STEPS do
		if vault.Ticket ~= ticket then
			return
		end
		vault.Door:PivotTo(from:Lerp(goal, step / SLIDE_STEPS))
		task.wait(SLIDE_SECONDS / SLIDE_STEPS)
	end
end

-- Nobody gets locked in.
local function clearRoom(vault: Vault)
	local front = vault.ClosedFrame * CFrame.new(0, 3, -4)
	for _, player in Players:GetPlayers() do
		local position = Reach.getPosition(player)
		local offset = position and vault.Room.CFrame:PointToObjectSpace(position)
		local reach = vault.Room.Size / 2 + PLAYER_SIZE / 2
		if
			offset
			and math.abs(offset.X) < reach.X
			and math.abs(offset.Y) < reach.Y
			and math.abs(offset.Z) < reach.Z
		then
			(player.Character :: Model):PivotTo(front)
		end
	end
end

function Module.set(bankName: string, scene: ("Switch" | "Grab")?, lootCount: number)
	local vault = vaults[bankName]
	if not vault then
		return
	end
	vault.Ticket += 1
	if vault.Spots then
		vault.Spots:Destroy()
		vault.Spots = nil
	end
	if scene then
		local spots = Instance.new("Folder")
		spots.Name = "VaultSpots"
		spots.Parent = workspace
		vault.Spots = spots
	end
	if scene == "Switch" then
		addSwitches(vault)
	elseif scene == "Grab" then
		addCash(vault, lootCount)
		task.spawn(slideAsync, vault, vault.OpenFrame)
	else
		local ticket = vault.Ticket
		task.delay(CLOSE_SECONDS, function()
			if vault.Ticket == ticket then
				clearRoom(vault)
				slideAsync(vault, vault.ClosedFrame)
				clearRoom(vault)
			end
		end)
	end
end

return Module

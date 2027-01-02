--!strict

-- Fills the streets around this player. All of it is for show and only on this screen: the
-- server knows nothing about it, and nothing is sent.

const CollectionService = game:GetService("CollectionService")
const Lighting = game:GetService("Lighting")
const Players = game:GetService("Players")
const RunService = game:GetService("RunService")
const UserInputService = game:GetService("UserInputService")

const CityLifeCatalog = require("./CityLifeCatalog")
const DayNightSharedService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/DayNightSystem/SystemPackage/DayNightSharedService"
)
const MapData = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/Implementation/MapData"
)
const MapMath = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/MapMath"
)
const Posts = require("./Posts")
const RoadGraph = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/PoliceSystem/Implementation/RoadGraph"
)
const Scene = require("./Scene")
const SettingsClientService = require(
	"@game/ServerScriptService/Modules/Systems/Core/SettingsSystem/SystemPackage/SettingsClientService"
)
const SignalClock = require("../SystemPackage/SignalClock")
const Traffic = require("./Traffic")
const WalkGraph = require("../SystemPackage/WalkGraph")
const Walkers = require("./Walkers")

const POPULATE_SECONDS, NOTICE_SECONDS = 0.5, 0.1
const SIGNAL_DISTANCE = 450
-- The order of the lamps in a signal, from the top.
const LAMPS = {
	{ Name = "Light1", Light = "Red", Color = Color3.fromRGB(255, 60, 50) },
	{ Name = "Light2", Light = "Yellow", Color = Color3.fromRGB(255, 190, 60) },
	{ Name = "Light3", Light = "Green", Color = Color3.fromRGB(70, 230, 110) },
}

local Module = {}

local isOn = true
local shownLights = setmetatable({} :: { [Instance]: string? }, { __mode = "k" })
local scene: Scene.Scene = {
	Eye = Vector3.zero,
	Area = CityLifeCatalog.Areas.Elsewhere,
	IsNight = false,
	Share = 1,
	Players = {},
	Citizens = {},
	Vehicles = {},
	Traffic = {},
}

local function updateScene()
	scene.Eye = workspace.CurrentCamera.CFrame.Position
	local area = MapMath.getAreaName(MapData, Vector2.new(scene.Eye.X, scene.Eye.Z))
	scene.Area = area and CityLifeCatalog.Areas[area] or CityLifeCatalog.Areas.Elsewhere
	scene.IsNight = DayNightSharedService:IsNight(Lighting.ClockTime)
	local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local weather = workspace:GetAttribute("Weather")
	scene.Share = (if isTouch then CityLifeCatalog.TouchShare else 1)
		* (CityLifeCatalog.WeatherShares[weather :: string] or 1)
end

-- The players and the cars that they, and the police, drive.
local function noticeMovers()
	table.clear(scene.Players)
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character.PrimaryPart
		if root then
			table.insert(scene.Players, root.Position)
		end
	end
	table.clear(scene.Vehicles)
	for _, vehicle in CollectionService:GetTagged("Vehicle") do
		if vehicle:IsA("Model") and vehicle:IsDescendantOf(workspace) then
			local root = vehicle.PrimaryPart or vehicle:FindFirstChildWhichIsA("BasePart")
			if root then
				local speed = root.AssemblyLinearVelocity.Magnitude
				table.insert(scene.Vehicles, { Position = root.Position, Speed = speed })
			end
		end
	end
end

-- Switches the lamps, and tells the traffic which signals are near.
local function updateSignals()
	local near = {} :: { { Position: Vector3, Heading: Vector3 } }
	local serverTime = workspace:GetServerTimeNow()
	for _, signal in CollectionService:GetTagged(CityLifeCatalog.SignalTag) do
		if not signal:IsA("Model") then
			continue
		end
		local pivot = signal:GetPivot()
		if (pivot.Position - scene.Eye).Magnitude > SIGNAL_DISTANCE then
			continue
		end
		table.insert(near, { Position = pivot.Position, Heading = pivot.LookVector })
		local light = SignalClock.getLight(serverTime, pivot.LookVector)
		if shownLights[signal] == light then
			continue
		end
		shownLights[signal] = light
		for _, lamp in LAMPS do
			local part = signal:FindFirstChild(lamp.Name)
			if part and part:IsA("BasePart") then
				local isLit = lamp.Light == light
				part.Color = if isLit then lamp.Color else lamp.Color:Lerp(Color3.new(), 0.7)
				part.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
	end
	Traffic.setSignals(near)
end

local function createNodes()
	Walkers.setNodes(WalkGraph.build(MapData.Roads, CityLifeCatalog.Sidewalks))
	-- Each half takes a moment on a phone.
	task.wait()
	local streets = {}
	for _, line in MapData.Roads do
		-- Highways and their ramps are over other streets, and carry no traffic here.
		if CityLifeCatalog.Lanes[line[1]] then
			table.insert(streets, line)
		end
	end
	Traffic.setNodes(RoadGraph.build(streets, function()
		return 0
	end))
end

local function populateAsync()
	while true do
		updateScene()
		updateSignals()
		if isOn then
			debug.profilebegin("CityLife:Populate")
			Walkers.populate(scene)
			Traffic.populate(scene)
			Posts.populate(scene)
			debug.profileend()
		end
		task.wait(POPULATE_SECONDS)
	end
end

function Module:Start()
	task.spawn(function()
		createNodes()
		populateAsync()
	end)
	local sinceNotice = 0
	RunService.Heartbeat:Connect(function(seconds)
		if not isOn then
			return
		end
		debug.profilebegin("CityLife:Step")
		sinceNotice += seconds
		if sinceNotice >= NOTICE_SECONDS then
			sinceNotice = 0
			noticeMovers()
			local character = Players.LocalPlayer.Character
			if character and character.PrimaryPart then
				Posts.greet(character.PrimaryPart.Position)
			end
		end
		-- After a long freeze, nobody jumps ahead.
		local step = math.min(seconds, 0.1)
		Walkers.step(step, scene)
		Traffic.step(step, scene)
		debug.profileend()
	end)
	SettingsClientService:ObserveChanged(function()
		isOn = SettingsClientService:Get("CityLife") == "On"
		if not isOn then
			Walkers.clear()
			Traffic.clear()
			Posts.clear()
			table.clear(scene.Citizens)
			table.clear(scene.Traffic)
		end
	end)
end

return Module

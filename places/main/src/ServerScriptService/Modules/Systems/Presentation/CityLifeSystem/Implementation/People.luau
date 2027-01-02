--!strict

-- The bodies of the people in the city. They only exist on this player's screen, and nothing
-- can bump into them.

const Players = game:GetService("Players")

const CityLifeCatalog = require("./CityLifeCatalog")
const Outfitter = require(
	"@game/ServerScriptService/Modules/Systems/Gameplay/CosmeticSystem/Implementation/Outfitter"
)

export type Person = {
	Model: Model,
	Root: BasePart,
	-- From the ground to the middle of the root.
	Height: number,
	Tracks: { [string]: AnimationTrack },
}

-- Each walk cycle fits this speed, so that feet don't slide.
const WALK_SPEED = 9

local Module = {}

local templates = {} :: { [string]: Model? }
local isLoading = {} :: { [string]: boolean? }

local function createTemplateAsync(name: string): Model
	local look = CityLifeCatalog.Looks[name]
	local own = Instance.new("HumanoidDescription")
	for property, id in CityLifeCatalog.Bodies[look.Body] do
		(own :: any)[property] = id
	end
	local wear = look.Wear :: any
	local model = Players:CreateHumanoidModelFromDescription(
		Outfitter.compose(own, wear),
		Enum.HumanoidRigType.R15
	)
	Outfitter.finish(model, wear)
	model.Name = "Citizen"
	for _, thing in model:GetDescendants() do
		if thing:IsA("BasePart") then
			thing.CanCollide, thing.CanTouch, thing.CanQuery = false, false, false
			-- A humanoid makes its torso solid again.
			thing.CollisionGroup = CityLifeCatalog.CollisionGroup
		elseif thing:IsA("LocalScript") or thing:IsA("Script") or thing:IsA("BodyColors") then
			-- Body colors would paint over the skin that each person gets.
			thing:Destroy()
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.EvaluateStateMachine = false
	local root = model.PrimaryPart :: BasePart
	root.Anchored = true
	return model
end

-- Someone in this look, or nil while it still loads for the first time.
function Module.create(name: string, random: Random): Person?
	local template = templates[name]
	if not template then
		if not isLoading[name] then
			isLoading[name] = true
			task.spawn(function()
				-- Fails when Roblox's servers don't answer. The next try is a while later.
				local isDone, result = pcall(createTemplateAsync, name)
				if isDone then
					templates[name] = result
				else
					task.wait(20)
				end
				isLoading[name] = nil
			end)
		end
		return nil
	end
	local model = template:Clone()
	local skin = CityLifeCatalog.Skins[random:NextInteger(1, #CityLifeCatalog.Skins)]
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.Color = skin
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model.PrimaryPart :: BasePart
	return {
		Model = model,
		Root = root,
		Height = humanoid.HipHeight + root.Size.Y / 2,
		Tracks = {},
	}
end

function Module.place(person: Person, frame: CFrame)
	person.Model:PivotTo(frame)
	person.Model.Parent = workspace
end

-- Plays only this animation, and returns it.
function Module.animate(person: Person, name: string, speed: number?): AnimationTrack
	for other, track in person.Tracks do
		if other ~= name and track.IsPlaying then
			track:Stop(0.25)
		end
	end
	local track = person.Tracks[name]
	if not track then
		local humanoid = person.Model:FindFirstChildOfClass("Humanoid") :: Humanoid
		local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
		animator.Parent = humanoid
		local animation = Instance.new("Animation")
		animation.AnimationId = CityLifeCatalog.Animations[name]
		local newTrack = (animator :: Animator):LoadAnimation(animation)
		newTrack.Looped = name ~= "Wave"
		person.Tracks[name] = newTrack
		track = newTrack
	end
	if not track.IsPlaying then
		track:Play(0.25)
	end
	track:AdjustSpeed(if speed then speed / WALK_SPEED else 1)
	return track
end

function Module.remove(person: Person)
	person.Model:Destroy()
end

return Module

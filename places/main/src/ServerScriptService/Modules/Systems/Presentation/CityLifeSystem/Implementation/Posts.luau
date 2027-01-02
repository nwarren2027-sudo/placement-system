--!strict

-- The people who stay in one place: those who sit around the city, and the clerks at the
-- checkouts.

const CollectionService = game:GetService("CollectionService")
const TextChatService = game:GetService("TextChatService")

const CityLifeCatalog = require("./CityLifeCatalog")
const People = require("./People")
const Scene = require("./Scene")

type Post = { Person: People.Person, Frame: CFrame, IsClerk: boolean, GreetsAt: number }

const SIT_DISTANCE, CLERK_DISTANCE, KEEP_DISTANCE = 130, 90, 30
const MAX_SITTERS, MAX_CLERKS = 10, 4
-- How long someone stays on a seat. Everyone sees the same people sit down.
const SIT_SECONDS = 240
const GREET_DISTANCE, GREET_SECONDS = 11, 45
-- From the checkout to its clerk, and how far a wall can be.
const CLERK_SPOT, WALL_DISTANCE = 2.4, 40

local Module = {}

local posts = {} :: { [Instance]: Post? }

-- A number from 0 to 1 that is the same for everyone.
local function getShare(place: Vector3, salt: number): number
	return Random.new(math.floor(place.X * 7 + place.Z * 131 + salt * 7919)):NextNumber()
end

local function isTaken(place: Vector3, density: number): boolean
	local shift = getShare(place, 0) * SIT_SECONDS
	local turn = (workspace:GetServerTimeNow() + shift) // SIT_SECONDS % 10000
	return getShare(place, turn) < density
end

-- Behind the counter is where the wall is closer.
local function findClerkFrame(register: Model): CFrame?
	local pivot = register:GetPivot()
	local sides = {}
	for _, side in { 1, -1 } do
		local from = pivot.Position + Vector3.yAxis * 1.5 + pivot.LookVector * side * 1.2
		local hit = workspace:Raycast(from, pivot.LookVector * side * WALL_DISTANCE)
		sides[side] = if hit then hit.Distance else WALL_DISTANCE
	end
	local side = if sides[1] < sides[-1] then 1 else -1
	local place = pivot.Position + pivot.LookVector * side * math.min(CLERK_SPOT, sides[side] + 0.2)
	local ground = Scene.findGround(place, place.Y + 1, place.Y - 6)
	return ground and CFrame.lookAlong(ground.Position, pivot.LookVector * -side)
end

local function add(key: Instance, look: string, frame: CFrame, isClerk: boolean)
	local person = People.create(look, Random.new(math.floor(frame.X * 31 + frame.Z)))
	if not person then
		return
	end
	local lift = if isClerk then Vector3.yAxis * person.Height else Vector3.zero
	People.place(person, frame + lift)
	People.animate(person, if isClerk then "Idle" else "Sit")
	posts[key] = { Person = person, Frame = frame, IsClerk = isClerk, GreetsAt = 0 }
end

type Choice = { Key: Model, Distance: number }

local function findNearest(
	models: { Instance },
	eye: Vector3,
	reach: number,
	most: number,
	isWanted: (model: Model) -> boolean
): { Choice }
	local choices = {} :: { Choice }
	for _, model in models do
		if not model:IsA("Model") then
			continue
		end
		local distance = (model:GetPivot().Position - eye).Magnitude
		if distance < reach and isWanted(model) then
			table.insert(choices, { Key = model, Distance = distance })
		end
	end
	table.sort(choices, function(a, b)
		return a.Distance < b.Distance
	end)
	for index = #choices, most + 1, -1 do
		choices[index] = nil
	end
	return choices
end

-- Seats people near the player, and puts clerks behind the checkouts.
function Module.populate(scene: Scene.Scene)
	local density = if scene.IsNight then scene.Area.Seats.Night else scene.Area.Seats.Day
	local seats = findNearest(
		CollectionService:GetTagged(CityLifeCatalog.SeatTag),
		scene.Eye,
		SIT_DISTANCE,
		math.round(MAX_SITTERS * scene.Share),
		function(model)
			return isTaken(model:GetPivot().Position, density)
		end
	)
	local checkouts = findNearest(
		CollectionService:GetTagged("Interactable"),
		scene.Eye,
		CLERK_DISTANCE,
		MAX_CLERKS,
		function(model)
			-- Nobody works in a closed store.
			return model.Name == "CashRegister" and not model:GetAttribute("ClosedText")
		end
	)
	local wanted = {} :: { [Instance]: boolean? }
	for _, choices in { seats, checkouts } do
		for _, choice in choices do
			wanted[choice.Key] = true
		end
	end
	for key, post in posts :: { [Instance]: Post } do
		local isGone = not key:IsDescendantOf(workspace)
		local place = post.Frame.Position
		local isSeen = (place - scene.Eye).Magnitude < KEEP_DISTANCE or Scene.isOnScreen(place)
		if isGone or (not wanted[key] and not isSeen) then
			People.remove(post.Person)
			posts[key] = nil
		end
	end
	for _, choice in seats do
		local seat = choice.Key
		local offset = CityLifeCatalog.Seats[seat.Name]
		if posts[seat] or not offset then
			continue
		end
		local pivot = seat:GetPivot()
		-- Nobody appears in plain view.
		if choice.Distance < SIT_DISTANCE * 0.6 and Scene.isOnScreen(pivot.Position) then
			continue
		end
		local looks = scene.Area.Looks
		local pick = math.ceil(getShare(pivot.Position, 1) * #looks)
		add(seat, looks[math.max(1, pick)], pivot * offset, false)
	end
	for _, choice in checkouts do
		if not posts[choice.Key] then
			local frame = findClerkFrame(choice.Key)
			if frame then
				local pick = math.floor(frame.X) % #CityLifeCatalog.Clerks + 1
				add(choice.Key, CityLifeCatalog.Clerks[pick], frame, true)
			end
		end
	end
end

-- Clerks wave at a player who comes to them.
function Module.greet(place: Vector3)
	local now = os.clock()
	for _, post in posts :: { [Instance]: Post } do
		if
			not post.IsClerk
			or now < post.GreetsAt
			or (post.Frame.Position - place).Magnitude > GREET_DISTANCE
		then
			continue
		end
		post.GreetsAt = now + GREET_SECONDS
		local track = People.animate(post.Person, "Wave")
		task.delay(2, function()
			if track.IsPlaying then
				People.animate(post.Person, "Idle")
			end
		end)
		local head = post.Person.Model:FindFirstChild("Head")
		if head then
			local greetings = CityLifeCatalog.Greetings
			TextChatService:DisplayBubble(head, greetings[math.random(#greetings)])
		end
	end
end

function Module.clear()
	for _, post in posts :: { [Instance]: Post } do
		People.remove(post.Person)
	end
	table.clear(posts)
end

return Module

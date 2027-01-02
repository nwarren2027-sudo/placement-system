--!strict

--[[
	Runs players' shifts at work. A shift is a run of steps that is paid once, at its
	end, and then starts over somewhere new. Every step is checked here: a client only
	asks to begin or to stop.
]]

const Players = game:GetService("Players")

const JobNetwork = require("./JobNetwork")
const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")

export type Step = {
	-- Use is done on foot at the position. Drive is done by stopping the work vehicle there.
	-- Fish is a Use that waits for a bite.
	Kind: "Use" | "Drive" | "Fish",
	Text: string,
	-- The name of the spot, for the waypoint.
	Place: string,
	Position: Vector3,
	-- What the button at the spot says.
	Action: string?,
	-- How long the work takes once it is started.
	Seconds: number?,
	-- What the player holds on the way to this step.
	Carry: string?,
	-- Someone who waits at this step, or rides in the work vehicle during it.
	Rider: { Name: string, Look: number, IsAboard: boolean }?,
}
-- Stands in the world until the run passes this step.
export type Prop = { Model: string, Frame: CFrame, LastStep: number, IsSmoking: boolean? }
export type Plan = {
	Steps: { Step },
	Props: { Prop }?,
	Pay: number,
	-- Extra pay for a run that is over within TipSeconds.
	Tip: number?,
	TipSeconds: number?,
	-- Hands over what the run was for, once. The shift ends without pay if it returns false.
	Finish: (() -> boolean)?,
	-- The run is over without pay this long after it starts.
	LimitSeconds: number?,
	-- Shown in place of the usual message when a run ends early.
	LostText: string?,
	-- Runs when the shift ends, for any reason.
	Ended: (() -> ())?,
}
type Phase = "Working" | "Waiting" | "Bite"
-- What the player's screen shows. Times are in workspace:GetServerTimeNow().
export type View = {
	JobId: string,
	Pay: number,
	Tip: number?,
	TipUntil: number?,
	LimitUntil: number?,
	Index: number,
	Count: number,
	Kind: "Use" | "Drive" | "Fish",
	Text: string,
	Place: string,
	Position: Vector3,
	Phase: Phase?,
	PhaseUntil: number?,
}
export type Shift = {
	JobId: string,
	Plan: Plan,
	Index: number,
	-- Missing when the work comes without one.
	Vehicle: Model?,
}
type State = Shift & {
	PlanStart: number,
	StepStart: number,
	-- Nobody could have traveled to the step sooner than this.
	ReadyAt: number,
	Phase: Phase?,
	PhaseUntil: number?,
	-- Goes up with every change, so that a timer can tell it is out of date.
	Ticket: number,
}
export type Config = {
	-- A new run of the job near a position, or nil when there is none to do, and maybe why.
	CreatePlan: (player: Player, jobId: string, from: Vector3) -> (Plan?, string?),
	-- Lends the vehicle the job comes with, near the board at this position.
	LendVehicle: (player: Player, jobId: string, board: Vector3) -> Model?,
	TakeVehicle: (vehicle: Model) -> (),
	-- Where the work vehicle is and how fast it moves, while this player drives it.
	GetDriven: (player: Player, vehicle: Model) -> (Vector3?, number),
	-- Puts a step's things in the world, such as its marker, and takes away the last step's.
	ShowStep: (player: Player, shift: Shift) -> (),
	ShowPhase: (player: Player, phase: Phase?) -> (),
	ClearRun: (player: Player) -> (),
	Pay: (player: Player, jobId: string, amount: number) -> boolean,
	Notify: (player: Player, message: string) -> (),
}

const BOARD_DISTANCE = 16
const USE_DISTANCE = 11
const DRIVE_DISTANCE = 42
const STOPPED_SPEED = 5
-- Faster than any car, in studs per second.
const MAX_TRAVEL_SPEED = 260
const CHECK_SECONDS = 0.5
const IDLE_SECONDS = 15 * 60
const BITE_SECONDS = NumberRange.new(3, 8)
const REEL_SECONDS = 2.5

local Module = {}

Module.ReelSeconds = REEL_SECONDS

local config = nil :: Config?
local shifts = {} :: { [Player]: State? }
local boards = {} :: { [Player]: Vector3? }
local limiter = RateLimiter.new(4)
local random = Random.new()
local bonusJob, bonusShare = nil :: string?, 0
local finishListeners = {} :: { (player: Player, jobId: string) -> () }

local function getConfig(): Config
	if not config then
		error("JobServerService:Configure must be called first")
	end
	return config
end

-- Runs the listener each time a player finishes a job.
function Module:ObserveFinished(listener: (player: Player, jobId: string) -> ())
	table.insert(finishListeners, listener)
end

-- Until the next call, this job pays this share on top. Nil ends it.
function Module:SetBonus(jobId: string?, share: number)
	bonusJob, bonusShare = jobId, share
end

function Module:GetBonus(jobId: string): number
	return if jobId == bonusJob then bonusShare else 0
end

--[[
	Sets where runs of work, vehicles, and money come from. Call it once, from a
	setup's Init.
]]
function Module:Configure(newConfig: Config)
	config = newConfig
end

function Module:GetShift(player: Player): Shift?
	return shifts[player]
end

local function send(player: Player, shift: State)
	const plan = shift.Plan
	const step = plan.Steps[shift.Index]
	local view: View = {
		JobId = shift.JobId,
		Pay = plan.Pay,
		Tip = plan.Tip,
		TipUntil = if plan.TipSeconds then shift.PlanStart + plan.TipSeconds else nil,
		LimitUntil = if plan.LimitSeconds then shift.PlanStart + plan.LimitSeconds else nil,
		Index = shift.Index,
		Count = #plan.Steps,
		Kind = step.Kind,
		Text = step.Text,
		Place = step.Place,
		Position = step.Position,
		Phase = shift.Phase,
		PhaseUntil = shift.PhaseUntil,
	}
	JobNetwork.Changed:FireClient(player, view)
end

local function setPhase(player: Player, shift: State, phase: Phase?, seconds: number?): number
	shift.Ticket += 1
	shift.Phase = phase
	shift.PhaseUntil = if seconds then workspace:GetServerTimeNow() + seconds else nil
	getConfig().ShowPhase(player, phase)
	send(player, shift)
	return shift.Ticket
end

local function beginStep(player: Player, shift: State, index: number)
	const now = workspace:GetServerTimeNow()
	const step = shift.Plan.Steps[index]
	const from = Reach.getPosition(player) or step.Position
	shift.Index = index
	shift.StepStart = now
	shift.ReadyAt = now + (step.Position - from).Magnitude / MAX_TRAVEL_SPEED
	getConfig().ShowStep(player, shift)
	setPhase(player, shift, nil)
end

local function endShift(player: Player)
	const shift = shifts[player]
	if not shift then
		return
	end
	shifts[player] = nil
	shift.Ticket += 1
	getConfig().ClearRun(player)
	if shift.Vehicle then
		getConfig().TakeVehicle(shift.Vehicle)
	end
	JobNetwork.Changed:FireClient(player, nil)
	if shift.Plan.Ended then
		shift.Plan.Ended()
	end
end

local function finishRun(player: Player, shift: State)
	const plan = shift.Plan
	const now = workspace:GetServerTimeNow()
	const isQuick = plan.TipSeconds ~= nil and now - shift.PlanStart <= plan.TipSeconds
	const amount = plan.Pay + (if isQuick then plan.Tip or 0 else 0)
	if plan.Finish and not plan.Finish() then
		endShift(player)
		getConfig().Notify(player, "Your shift ended because this delivery isn't needed anymore.")
		return
	end
	getConfig().ClearRun(player)
	-- The next run replaces this one before any money moves, so a run can't pay twice.
	const nextPlan =
		getConfig().CreatePlan(player, shift.JobId, Reach.getPosition(player) or Vector3.zero)
	if nextPlan then
		shift.Plan = nextPlan
		shift.PlanStart = now
		beginStep(player, shift, 1)
	else
		endShift(player)
	end
	if amount > 0 and not getConfig().Pay(player, shift.JobId, amount) then
		getConfig().Notify(player, "Your pay couldn't be added. Your cash may be full.")
	end
	for _, listener in finishListeners do
		listener(player, shift.JobId)
	end
end

local function finishStep(player: Player, shift: State)
	if shift.Index < #shift.Plan.Steps then
		beginStep(player, shift, shift.Index + 1)
	else
		finishRun(player, shift)
	end
end

-- Runs later, unless the shift has changed by then.
local function after(player: Player, shift: State, ticket: number, seconds: number, run: () -> ())
	task.delay(seconds, function()
		if shifts[player] == shift and shift.Ticket == ticket then
			run()
		end
	end)
end

local function work(player: Player, shift: State, seconds: number)
	const ticket = setPhase(player, shift, "Working", seconds)
	after(player, shift, ticket, seconds, function()
		if Reach.isNear(player, shift.Plan.Steps[shift.Index].Position, USE_DISTANCE) then
			finishStep(player, shift)
		else
			setPhase(player, shift, nil)
			getConfig().Notify(player, "You left before it was done. Go back and start it again.")
		end
	end)
end

local function fish(player: Player, shift: State)
	if shift.Phase == "Bite" then
		finishStep(player, shift)
		return
	end
	if shift.Phase == "Waiting" then
		setPhase(player, shift, nil)
		getConfig().Notify(player, "Too soon! Wait for the bite, then reel it in.")
		return
	end
	const ticket = setPhase(player, shift, "Waiting")
	after(player, shift, ticket, random:NextNumber(BITE_SECONDS.Min, BITE_SECONDS.Max), function()
		const biteTicket = setPhase(player, shift, "Bite", REEL_SECONDS)
		after(player, shift, biteTicket, REEL_SECONDS, function()
			setPhase(player, shift, nil)
			getConfig().Notify(player, "It got away. Cast again.")
		end)
	end)
end

--[[
	Does the step the player is standing at. Returns a message for them when they can't.
]]
function Module:UseSpot(player: Player): string?
	const shift = shifts[player]
	const step = shift and shift.Plan.Steps[shift.Index]
	if not shift or not step or step.Kind == "Drive" or shift.Phase == "Working" then
		return nil
	end
	if not Reach.isNear(player, step.Position, USE_DISTANCE) then
		return "You're too far away."
	end
	if workspace:GetServerTimeNow() < shift.ReadyAt then
		return "You got here too fast. Wait a moment and try again."
	end
	if step.Kind == "Fish" then
		fish(player, shift)
	elseif step.Seconds then
		work(player, shift, step.Seconds)
	else
		finishStep(player, shift)
	end
	return nil
end

-- Shows the jobs to a player at a board. They can only start one from there.
function Module:OpenBoard(player: Player, position: Vector3)
	boards[player] = position
	JobNetwork.Opened:FireClient(player, position)
end

function Module:StartShift(player: Player, jobId: string): string?
	const board = boards[player]
	if not board or not Reach.isNear(player, board, BOARD_DISTANCE) then
		return "Go to a job board to start work."
	end
	const plan, problem = getConfig().CreatePlan(player, jobId, board)
	if not plan then
		return problem or "There's no work like that near here. Try another board."
	end
	endShift(player)
	const vehicle = getConfig().LendVehicle(player, jobId, board)
	if not vehicle then
		return "There's no free parking space for your work vehicle. Try again soon."
	end
	Module:StartPlan(player, jobId, plan, vehicle)
	return nil
end

-- Starts a run that didn't come from a board. It replaces any other shift.
function Module:StartPlan(player: Player, jobId: string, plan: Plan, vehicle: Model?)
	endShift(player)
	const now = workspace:GetServerTimeNow()
	local shift: State = {
		JobId = jobId,
		Plan = plan,
		Index = 1,
		Vehicle = vehicle,
		PlanStart = now,
		StepStart = now,
		ReadyAt = now,
		Ticket = 0,
	}
	shifts[player] = shift
	beginStep(player, shift, 1)
end

-- Ends the shift without pay for the unfinished run.
function Module:Quit(player: Player)
	endShift(player)
end

local function check(player: Player, shift: State)
	const now = workspace:GetServerTimeNow()
	const limit = shift.Plan.LimitSeconds
	if not Reach.getPosition(player) or (limit and now - shift.PlanStart > limit) then
		endShift(player)
		getConfig().Notify(
			player,
			shift.Plan.LostText or "Your shift ended. Visit a job board to start another."
		)
		return
	end
	if now - shift.StepStart > IDLE_SECONDS then
		endShift(player)
		getConfig().Notify(player, "Your shift ended because you stopped working.")
		return
	end
	const step = shift.Plan.Steps[shift.Index]
	if step.Kind ~= "Drive" then
		return
	end
	const vehicle = shift.Vehicle
	if not vehicle or not vehicle.Parent then
		endShift(player)
		getConfig().Notify(player, "Your shift ended because the work vehicle is gone.")
		return
	end
	const position, speed = getConfig().GetDriven(player, vehicle)
	if
		position
		and speed < STOPPED_SPEED
		and now >= shift.ReadyAt
		and (position - step.Position).Magnitude <= DRIVE_DISTANCE
	then
		finishStep(player, shift)
	end
end

local function onRequest(player: Player, action: unknown, jobId: unknown)
	if not limiter:Allow(player) then
		return
	end
	if action == "Start" and typeof(jobId) == "string" then
		const problem = Module:StartShift(player, jobId)
		if problem then
			getConfig().Notify(player, problem)
		end
	elseif action == "Quit" then
		Module:Quit(player)
	end
end

function Module:Init()
	JobNetwork.Request.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player)
		endShift(player)
		boards[player] = nil
	end)
end

function Module:Start()
	task.spawn(function()
		while true do
			task.wait(CHECK_SECONDS)
			for player, shift in table.clone(shifts) do
				check(player, shift :: State)
			end
		end
	end)
end

return Module

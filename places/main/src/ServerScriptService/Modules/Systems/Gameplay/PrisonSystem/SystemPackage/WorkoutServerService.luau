--!strict

const Players = game:GetService("Players")

const PrisonNetwork = require("./PrisonNetwork")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")
const WorkoutRules = require("./WorkoutRules")

export type Config = {
	OnFinished: (player: Player) -> (),
}
type Session = { Reps: number, StartedAt: number, Position: Vector3 }

const REST_SECONDS = 20
-- The player's own clock decides, as far as it agrees with this one.
const LATENCY_SECONDS = 0.6

local Module = {}

local config = nil :: Config?
local sessions = {} :: { [Player]: Session? }
local restUntil = {} :: { [Player]: number? }

function Module:Configure(newConfig: Config)
	config = newConfig
end

local function send(player: Player, session: Session, wasGood: boolean?)
	local view: WorkoutRules.View = {
		Reps = session.Reps,
		RepCount = WorkoutRules.RepCount,
		StartedAt = session.StartedAt,
		WasGood = wasGood,
		Position = session.Position,
	}
	PrisonNetwork.Workout:FireClient(player, view)
end

-- Returns why not when the player can't.
function Module:Begin(player: Player, position: Vector3): string?
	local left = (restUntil[player] or 0) - os.clock()
	if left > 0 then
		return `🏋️ Your arms need a rest. Try again in {math.ceil(left)} seconds.`
	end
	local session = { Reps = 0, StartedAt = workspace:GetServerTimeNow(), Position = position }
	sessions[player] = session
	send(player, session)
	return nil
end

function Module:Stop(player: Player)
	if sessions[player] then
		sessions[player] = nil
		PrisonNetwork.Workout:FireClient(player, nil)
	end
end

-- elapsed is how far into the sweep the player saw themselves press.
function Module:Lift(player: Player, elapsed: unknown)
	local session = sessions[player]
	if not session or typeof(elapsed) ~= "number" then
		return
	end
	if not Reach.isNear(player, session.Position, WorkoutRules.Distance) then
		Module:Stop(player)
		return
	end
	local late = workspace:GetServerTimeNow() - session.StartedAt - elapsed
	-- Written so that NaN fails too.
	local isPossible = elapsed >= 0 and late >= -0.1 and late <= LATENCY_SECONDS
	local wasGood = isPossible and WorkoutRules.isGood(session.Reps, elapsed)
	session.Reps += if wasGood then 1 else 0
	session.StartedAt = workspace:GetServerTimeNow()
	if session.Reps < WorkoutRules.RepCount then
		send(player, session, wasGood)
		return
	end
	restUntil[player] = os.clock() + REST_SECONDS
	Module:Stop(player)
	if config then
		config.OnFinished(player)
	end
end

function Module:Start()
	Players.PlayerRemoving:Connect(function(player)
		sessions[player], restUntil[player] = nil, nil
	end)
end

return Module

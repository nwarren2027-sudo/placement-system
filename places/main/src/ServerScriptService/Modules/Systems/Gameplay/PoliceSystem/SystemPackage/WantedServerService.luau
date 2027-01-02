--!strict

--[[
	Who the police are after. Each offense raises a player's alert, staying out of sight
	lowers it one level at a time, and being held for a few seconds ends it. Whoever looks
	for players calls Watch() for each wanted one, several times a second.
]]

const Players = game:GetService("Players")

export type View = {
	Level: number,
	IsSeen: boolean,
	-- When the alert drops a level if nobody sees the player, in os.clock().
	DropsAt: number,
	IsHeld: boolean,
	-- Whether the police are still on their way to where the player is.
	IsComing: boolean,
}
export type Config = {
	Notify: (player: Player, message: string) -> (),
	-- Runs once each time the player is caught. They are no longer wanted by then.
	OnCaught: (player: Player, level: number) -> (),
	-- view is nil once the player isn't wanted.
	OnChanged: (player: Player, view: View?) -> (),
}
type State = {
	Level: number,
	Position: Vector3,
	SeenAt: number,
	HeldAt: number?,
	IsComing: boolean?,
}

const MAX_LEVEL = 3
const HIDE_SECONDS = 25
const HOLD_SECONDS = 3
-- Less than this long ago counts as seen now.
const SEEN_SECONDS = 1

local Module = {}

local config = nil :: Config?
local states = {} :: { [Player]: State? }

local function getConfig(): Config
	if not config then
		error("WantedServerService:Configure must be called first")
	end
	return config
end

function Module:Configure(newConfig: Config)
	config = newConfig
end

local function send(player: Player)
	local state = states[player]
	getConfig().OnChanged(
		player,
		if state
			then {
				Level = state.Level,
				IsSeen = os.clock() - state.SeenAt < SEEN_SECONDS,
				DropsAt = state.SeenAt + HIDE_SECONDS,
				IsHeld = state.HeldAt ~= nil,
				IsComing = state.IsComing == true,
			}
			else nil
	)
end

-- From 0 to 3.
function Module:GetLevel(player: Player): number
	local state = states[player]
	return if state then state.Level else 0
end

function Module:GetWanted(): { Player }
	local wanted = {}
	for player in states :: { [Player]: State } do
		table.insert(wanted, player)
	end
	return wanted
end

-- Where the police last saw the player or heard of them.
function Module:GetLastSeen(player: Player): Vector3?
	local state = states[player]
	return state and state.Position
end

--[[
	For an offense at this position. level is the alert it starts at, and an offense by
	someone who is wanted already always raises theirs.
]]
function Module:Report(player: Player, level: number, reason: string, position: Vector3)
	local state = states[player]
	local newLevel = math.min(math.max(level, if state then state.Level + 1 else 0), MAX_LEVEL)
	states[player] = { Level = newLevel, Position = position, SeenAt = os.clock() }
	getConfig().Notify(player, `🚨 {reason} Stay out of sight until they give up.`)
	send(player)
end

-- Someone told the police where the player is. It doesn't count as being seen.
function Module:Tip(player: Player, position: Vector3)
	local state = states[player]
	if state then
		state.Position = position
	end
end

function Module:Clear(player: Player)
	if states[player] then
		states[player] = nil
		send(player)
	end
end

--[[
	seenPosition is nil while nobody sees the player. isHeld is whether someone could grab
	them. While isComing, staying hidden doesn't count yet, so waiting at the scene is no
	way out.
]]
function Module:Watch(player: Player, seenPosition: Vector3?, isHeld: boolean, isComing: boolean?)
	local state = states[player]
	if not state then
		return
	end
	local now = os.clock()
	if seenPosition then
		state.Position = seenPosition
		state.SeenAt = now
	elseif isComing then
		state.SeenAt = math.max(state.SeenAt, now - SEEN_SECONDS)
	end
	state.IsComing = isComing and not seenPosition
	state.HeldAt = if isHeld then state.HeldAt or now else nil
	if state.HeldAt and now - state.HeldAt >= HOLD_SECONDS then
		states[player] = nil
		send(player)
		getConfig().OnCaught(player, state.Level)
		return
	end
	if now - state.SeenAt >= HIDE_SECONDS then
		state.Level -= 1
		state.SeenAt = now - SEEN_SECONDS
		if state.Level == 0 then
			states[player] = nil
			getConfig().Notify(player, "🏃 You lost them. The police have given up.")
		end
	end
	send(player)
end

function Module:Start()
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return Module

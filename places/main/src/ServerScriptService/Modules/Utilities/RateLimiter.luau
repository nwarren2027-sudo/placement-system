--!strict

type Window = { Start: number, Count: number }

const Module = {}

const Limiter = {}
Limiter.__index = Limiter
export type RateLimiter = typeof(setmetatable(
	{} :: { _Max: number, _Windows: { [Player]: Window } },
	Limiter
))

--[[
	Counts each player's requests in one-second windows. A slow connection delivers
	several honest requests at once, so a burst up to the limit is fine.
]]
function Module.new(maxPerSecond: number): RateLimiter
	-- Weak keys, so a player who left is forgotten without any cleanup.
	local windows = setmetatable({}, { __mode = "k" }) :: any
	return setmetatable({ _Max = maxPerSecond, _Windows = windows }, Limiter)
end

-- Counts one request, and returns whether it is within the limit.
function Limiter.Allow(self: RateLimiter, player: Player): boolean
	local now = os.clock()
	local window: Window = self._Windows[player] or { Start = now, Count = 0 }
	self._Windows[player] = window
	if now - window.Start >= 1 then
		window.Start = now
		window.Count = 0
	end
	window.Count += 1
	return window.Count <= self._Max
end

return Module

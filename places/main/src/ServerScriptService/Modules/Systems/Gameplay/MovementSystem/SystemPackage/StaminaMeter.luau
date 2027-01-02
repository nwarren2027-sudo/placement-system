--!strict

export type Settings = {
	Max: number,
	DrainPerSecond: number,
	RefillPerSecond: number,
	-- Seconds of rest before it refills.
	RefillDelay: number,
	-- Once empty, how much must come back before sprinting works again.
	RecoverAt: number,
}

local Module = {}

local StaminaMeter = {}
StaminaMeter.__index = StaminaMeter

type Fields = {
	_Settings: Settings,
	_Amount: number,
	_RestedFor: number,
	_IsExhausted: boolean,
}
export type StaminaMeter = typeof(setmetatable({} :: Fields, StaminaMeter))

function Module.new(settings: Settings): StaminaMeter
	return setmetatable({
		_Settings = settings,
		_Amount = settings.Max,
		_RestedFor = 0,
		_IsExhausted = false,
	}, StaminaMeter)
end

--[[
	Moves time forward. Returns whether the player really sprints, which is false
	while they are out of stamina.
]]
function StaminaMeter.Step(self: StaminaMeter, deltaTime: number, wantsSprint: boolean): boolean
	local settings = self._Settings
	if wantsSprint and not self._IsExhausted then
		self._RestedFor = 0
		self._Amount = math.max(self._Amount - settings.DrainPerSecond * deltaTime, 0)
		self._IsExhausted = self._Amount == 0
		return not self._IsExhausted
	end
	self._RestedFor += deltaTime
	if self._RestedFor >= settings.RefillDelay then
		local amount = self._Amount + settings.RefillPerSecond * deltaTime
		self._Amount = math.min(amount, settings.Max)
		if self._Amount >= settings.RecoverAt then
			self._IsExhausted = false
		end
	end
	return false
end

function StaminaMeter.GetFraction(self: StaminaMeter): number
	return self._Amount / self._Settings.Max
end

function StaminaMeter.IsExhausted(self: StaminaMeter): boolean
	return self._IsExhausted
end

return Module

--!strict

--[[
	Sounds that go on all the time, one over another, such as traffic and rain. Each fades
	in and out, and stays loaded once it was heard.
]]

const SoundService = game:GetService("SoundService")
const TweenService = game:GetService("TweenService")

export type Sounds = { [string]: number }

const FADE = TweenInfo.new(3, Enum.EasingStyle.Sine)

local Module = {}

local sounds = {} :: { [string]: Sound }
local volumes = {} :: { [string]: number? }

local function getSound(id: string, group: SoundGroup): Sound
	local sound = sounds[id]
	if not sound then
		local new = Instance.new("Sound")
		new.SoundId = id
		new.Looped = true
		new.Volume = 0
		new.SoundGroup = group
		new.Parent = SoundService
		sounds[id] = new
		return new
	end
	return sound
end

-- Plays these sounds, by id, at these volumes, and fades all others out.
function Module:Play(wanted: Sounds, group: SoundGroup)
	for id in wanted do
		getSound(id, group)
	end
	for id, sound in sounds do
		local volume = wanted[id] or 0
		if volumes[id] == volume then
			continue
		end
		volumes[id] = volume
		if volume > 0 and not sound.IsPlaying then
			sound:Play()
		end
		local tween = TweenService:Create(sound, FADE, { Volume = volume })
		tween.Completed:Once(function()
			if volumes[id] == 0 then
				sound:Stop()
			end
		end)
		tween:Play()
	end
end

return Module

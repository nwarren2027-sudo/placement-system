--!strict

--[[
	The rules of holding neighborhoods, with no side effects. A gang captures one by standing
	at its flag while nobody from another gang does.
]]

-- Who holds a neighborhood. Times are os.time().
export type Holder = {
	GangId: string,
	Name: string,
	Emblem: string,
	Color: string,
	-- Nobody can take it before this.
	LockedUntil: number,
	-- When it last paid, or was captured.
	PaidAt: number,
}
-- What is saved, for all neighborhoods at once. Version goes up with every change.
export type Holdings = { Version: number, Holders: { [string]: Holder } }
-- A capture under way. Progress goes from 0 to 1.
export type Contest = { GangId: string?, Progress: number }
export type Status = "Quiet" | "Rising" | "Falling" | "Blocked"
export type Gang = { Id: string, Name: string, Emblem: string, Color: string }

local Module = {}

Module.MaxHeld = 3
Module.LockSeconds = 600
Module.PaySeconds = 600
-- For one person, two, and three or more.
Module.CaptureSeconds = { 90, 60, 45 }
-- How long a whole capture takes to fade once nobody is there.
Module.FadeSeconds = 60

local function getSpeed(people: number): number
	local count = math.clamp(people, 1, #Module.CaptureSeconds)
	return 1 / Module.CaptureSeconds[count]
end

local function copy(holdings: Holdings): Holdings
	return { Version = holdings.Version + 1, Holders = table.clone(holdings.Holders) }
end

function Module.create(): Holdings
	return { Version = 0, Holders = {} }
end

function Module.countHeld(holdings: Holdings, gangId: string): number
	local count = 0
	for _, holder in holdings.Holders do
		count += if holder.GangId == gangId then 1 else 0
	end
	return count
end

--[[
	Moves a capture on. present counts the people of each gang at the flag who take part.
	A gang undoes another's progress before it makes its own.
]]
function Module.step(
	contest: Contest,
	present: { [string]: number },
	holderId: string?,
	seconds: number
): (Contest, Status)
	local defenders = holderId and present[holderId] or 0
	local challenger, people, gangs = nil :: string?, 0, 0
	for gangId, count in present do
		if gangId ~= holderId and count > 0 then
			challenger, people, gangs = gangId, count, gangs + 1
		end
	end
	local progress = contest.Progress
	if gangs > 1 or gangs == 1 and defenders > 0 then
		return contest, "Blocked"
	elseif challenger and (contest.GangId == challenger or progress == 0) then
		progress = math.min(progress + getSpeed(people) * seconds, 1)
		return { GangId = challenger, Progress = progress }, "Rising"
	elseif progress == 0 then
		return { Progress = 0 }, "Quiet"
	end
	local speed = if challenger or defenders > 0
		then getSpeed(math.max(people, defenders))
		else 1 / Module.FadeSeconds
	progress = math.max(progress - speed * seconds, 0)
	return { GangId = if progress > 0 then contest.GangId else nil, Progress = progress }, "Falling"
end

-- Why the gang can't capture this one now, or nil when it can.
function Module.getObstacle(
	holdings: Holdings,
	id: string,
	gangId: string,
	now: number
): ("Ours" | "Locked" | "Full")?
	local holder = holdings.Holders[id]
	if holder and holder.GangId == gangId then
		return "Ours"
	elseif holder and now < holder.LockedUntil then
		return "Locked"
	elseif Module.countHeld(holdings, gangId) >= Module.MaxHeld then
		return "Full"
	end
	return nil
end

-- Gives a neighborhood to a gang, or returns nil if it can't have it anymore.
function Module.capture(holdings: Holdings, id: string, gang: Gang, now: number): Holdings?
	if Module.getObstacle(holdings, id, gang.Id, now) then
		return nil
	end
	local new = copy(holdings)
	new.Holders[id] = {
		GangId = gang.Id,
		Name = gang.Name,
		Emblem = gang.Emblem,
		Color = gang.Color,
		LockedUntil = now + Module.LockSeconds,
		PaidAt = now,
	}
	return new
end

-- Marks what is due to the gang as paid. Returns how many neighborhoods pay, and nil for none.
function Module.collect(holdings: Holdings, gangId: string, now: number): (Holdings?, number)
	local new, count = copy(holdings), 0
	for id, holder in holdings.Holders do
		if holder.GangId == gangId and now - holder.PaidAt >= Module.PaySeconds then
			local paid = table.clone(holder)
			paid.PaidAt = now
			new.Holders[id] = paid
			count += 1
		end
	end
	return if count > 0 then new else nil, count
end

-- Takes over a gang's new name and look, or frees all it held when it is gone.
function Module.follow(holdings: Holdings, gang: Gang, isGone: boolean): Holdings?
	local new, hasChanged = copy(holdings), false
	for id, holder in holdings.Holders do
		if holder.GangId ~= gang.Id then
			continue
		end
		if isGone then
			new.Holders[id] = nil :: any
			hasChanged = true
		elseif holder.Emblem ~= gang.Emblem or holder.Color ~= gang.Color then
			local changed = table.clone(holder)
			changed.Name, changed.Emblem, changed.Color = gang.Name, gang.Emblem, gang.Color
			new.Holders[id] = changed
			hasChanged = true
		end
	end
	return if hasChanged then new else nil
end

return Module

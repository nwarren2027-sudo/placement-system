--!strict

-- From one hour of the game day to another, which may be on the next morning.
export type Hours = { Opens: number, Closes: number }

const Module = {}

function Module.isOpen(hours: Hours, clockTime: number): boolean
	if hours.Opens < hours.Closes then
		return clockTime >= hours.Opens and clockTime < hours.Closes
	end
	return clockTime >= hours.Opens or clockTime < hours.Closes
end

-- A whole hour, such as 7 AM.
function Module.format(hour: number): string
	return `{(hour - 1) % 12 + 1} {if hour % 24 < 12 then "AM" else "PM"}`
end

return Module

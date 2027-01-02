--!strict

const FADE_SECONDS = 0.3
const STREAM_SECONDS = 6

--[[
	Takes the player somewhere far away, out of any seat, behind a covered screen. Does
	nothing while they have no living character.
]]
return function(player: Player, frame: CFrame)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not character or not humanoid or not root then
		return
	end
	humanoid.Sit = false
	-- The client covers the screen while this is set.
	player:SetAttribute("IsMoving", true)
	task.wait(FADE_SECONDS)
	-- Held still until the floor there has reached the client.
	root.Anchored = true
	character:PivotTo(frame)
	-- Fails when the player leaves partway.
	pcall(function()
		player:RequestStreamAroundAsync(frame.Position, STREAM_SECONDS)
	end)
	task.wait(FADE_SECONDS)
	root.Anchored = false
	-- The client turns the camera once this clears, so it must know where it is by then.
	task.wait(FADE_SECONDS)
	player:SetAttribute("IsMoving", nil)
end

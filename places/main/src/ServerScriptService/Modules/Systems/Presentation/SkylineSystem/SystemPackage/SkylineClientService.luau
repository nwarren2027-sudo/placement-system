--!strict

--[[
	Shows plain stand-ins for big things far away and hides them up close, where
	streaming brings in the real thing.
]]

const CollectionService = game:GetService("CollectionService")

const UPDATE_INTERVAL = 0.25

local Module = {}

local function watchAsync(tag: string, distance: number)
	local positions: { [Model]: Vector3 } = {}
	local parents: { [Model]: Instance } = {}
	local function onShellAdded(shell: Instance)
		if shell:IsA("Model") and shell.Parent then
			positions[shell] = shell:GetPivot().Position
			parents[shell] = shell.Parent
		end
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(onShellAdded)
	for _, shell in CollectionService:GetTagged(tag) do
		onShellAdded(shell)
	end
	while true do
		local eye = workspace.CurrentCamera.CFrame.Position
		for shell, position in positions do
			local offset = (position - eye) * Vector3.new(1, 0, 1)
			local parent = if offset.Magnitude > distance then parents[shell] else nil
			if shell.Parent ~= parent then
				shell.Parent = parent
			end
		end
		task.wait(UPDATE_INTERVAL)
	end
end

--[[
	Shows the models with this tag only from farther away than distance, measured
	across the ground. Keep distance below the streaming radius.
]]
function Module:RegisterShellTag(tag: string, distance: number)
	task.spawn(watchAsync, tag, distance)
end

return Module

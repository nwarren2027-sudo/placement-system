--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")

export type View = {
	Id: string,
	Title: string,
	Icon: string,
	Text: string,
	EndsAt: number,
	Place: string?,
	Position: Vector3?,
}

const FOLDER_NAME = "CityEvent"

local Module = {}

local listeners = {} :: { (view: View?) -> () }

-- What is going on in the city, or nil.
function Module:GetView(): View?
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	return folder and folder:GetAttributes() :: any
end

-- Runs the listener now, and whenever something begins or ends.
function Module:ObserveChanged(listener: (view: View?) -> ())
	table.insert(listeners, listener)
	task.spawn(listener, Module:GetView())
end

function Module:Init()
	local function onChanged(child: Instance)
		if child.Name == FOLDER_NAME then
			for _, listener in listeners do
				task.spawn(listener, Module:GetView())
			end
		end
	end
	ReplicatedStorage.ChildAdded:Connect(onChanged)
	ReplicatedStorage.ChildRemoved:Connect(onChanged)
end

return Module

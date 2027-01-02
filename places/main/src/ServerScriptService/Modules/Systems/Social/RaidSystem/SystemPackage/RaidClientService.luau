--!strict

const ReplicatedStorage = game:GetService("ReplicatedStorage")

const RaidNetwork = require("./RaidNetwork")
const RaidRules = require("./RaidRules")

-- The raid everyone on the server may know about, from attributes.
export type Raid = {
	Phase: string,
	AttackerId: string,
	AttackerName: string,
	DefenderId: string,
	DefenderName: string,
	-- In server time.
	EndsAt: number,
	Taken: number,
	CrateValue: number,
	Home: Vector3,
	HomeName: string,
	Flag: Vector3,
	FlagName: string,
}

local Module = {}

local rivals = {} :: { RaidRules.Rival }
local raid = nil :: Raid?
local listeners = {} :: { () -> () }
local rivalListeners = {} :: { () -> () }

function Module:GetRaid(): Raid?
	return raid
end

-- As of the last answer to RequestRivals.
function Module:GetRivals(): { RaidRules.Rival }
	return rivals
end

function Module:ObserveRaid(listener: () -> ())
	table.insert(listeners, listener)
end

function Module:ObserveRivals(listener: () -> ())
	table.insert(rivalListeners, listener)
end

function Module:RequestRivals()
	RaidNetwork.Request:FireServer("List")
end

function Module:Raid(gangId: string)
	RaidNetwork.Request:FireServer("Start", gangId)
end

function Module:Init()
	RaidNetwork.Changed.OnClientEvent:Connect(function(newRivals)
		rivals = newRivals
		for _, listener in rivalListeners do
			listener()
		end
	end)
	task.spawn(function()
		local entry = ReplicatedStorage:WaitForChild("Raid")
		local function read()
			local values: any = entry:GetAttributes()
			raid = if values.Phase then values else nil
			for _, listener in listeners do
				listener()
			end
		end
		-- Set last, after everything else about the raid.
		entry:GetAttributeChangedSignal("Revision"):Connect(read)
		read()
	end)
end

return Module

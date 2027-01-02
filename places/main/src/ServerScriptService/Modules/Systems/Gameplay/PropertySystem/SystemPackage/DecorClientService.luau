--!strict

const Players = game:GetService("Players")

const DecorNetwork = require("./DecorNetwork")

export type State = {
	-- The property.
	Id: string,
	Count: number,
	Limit: number,
	-- How many of each item the player has put away.
	Stock: { [string]: number },
	Styles: { [string]: string },
	Upgrades: { [string]: number },
}

local Module = {}

local state = nil :: State?
local listeners = {} :: { () -> () }

-- The home of the player's own that they are in. Changing it does nothing.
function Module:GetState(): State?
	return state
end

-- The home itself, once it has loaded.
function Module:GetHome(): Model?
	for _, model in workspace:GetChildren() do
		local isOwn = model:GetAttribute("HomeOwner") == Players.LocalPlayer.UserId
		if isOwn and state and model:GetAttribute("Property") == state.Id then
			return model :: Model
		end
	end
	return nil
end

function Module:ObserveChanged(listener: () -> ())
	table.insert(listeners, listener)
	listener()
end

-- Each asks the server. Nothing changes unless it agrees.
function Module:Place(kind: string, position: Vector3, turn: number)
	DecorNetwork.Request:FireServer("Place", kind, position, turn)
end

function Module:Move(pieceId: string, position: Vector3, turn: number)
	DecorNetwork.Request:FireServer("Move", pieceId, position, turn)
end

function Module:PutAway(pieceId: string)
	DecorNetwork.Request:FireServer("PutAway", pieceId)
end

function Module:SetStyle(surface: string, styleId: string)
	DecorNetwork.Request:FireServer("Style", surface, styleId)
end

function Module:BuyUpgrade(upgradeId: string)
	DecorNetwork.Request:FireServer("Upgrade", upgradeId)
end

function Module:Init()
	DecorNetwork.Changed.OnClientEvent:Connect(function(newState)
		state = newState
		for _, listener in listeners do
			listener()
		end
	end)
end

return Module

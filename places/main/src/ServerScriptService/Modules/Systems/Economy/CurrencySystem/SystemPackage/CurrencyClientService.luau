--!strict

const CurrencyNetwork = require("./CurrencyNetwork")

type Account = {
	Cash: number,
	Bank: number,
	History: { { Time: number, Text: string, Amount: number } },
}
type Action = "Deposit" | "Withdraw" | "Transfer"

local Module = {}

local account = { Cash = 0, Bank = 0, History = {} } :: Account
local changedListeners = {} :: { () -> () }
local atmListeners = {} :: { (position: Vector3, distance: number) -> () }

-- The latest copy the server sent. Changing it does nothing.
function Module:GetAccount(): Account
	return account
end

function Module:ObserveChanged(listener: () -> ())
	table.insert(changedListeners, listener)
	listener()
end

--[[
	Runs the listener when the player opens an ATM, with where it is and how far from
	it they can go before it closes.
]]
function Module:ObserveAtmOpened(listener: (position: Vector3, distance: number) -> ())
	table.insert(atmListeners, listener)
end

-- Asks the server. The balances change only if it agrees.
function Module:Request(action: Action, amount: number, target: Player?)
	CurrencyNetwork.Request:FireServer(action, amount, target)
end

function Module:Init()
	CurrencyNetwork.Changed.OnClientEvent:Connect(function(newAccount)
		account = newAccount
		for _, listener in changedListeners do
			listener()
		end
	end)
	CurrencyNetwork.AtmOpened.OnClientEvent:Connect(function(position, distance)
		for _, listener in atmListeners do
			listener(position, distance)
		end
	end)
end

return Module

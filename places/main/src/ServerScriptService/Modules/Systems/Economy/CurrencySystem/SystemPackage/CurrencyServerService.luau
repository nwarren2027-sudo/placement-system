--!strict

const Players = game:GetService("Players")

const CurrencyNetwork = require("./CurrencyNetwork")
const RateLimiter = require("@game/ServerScriptService/Modules/Utilities/RateLimiter")
const Reach = require("@game/ServerScriptService/Modules/Utilities/Reach")
const formatMoney = require("@game/ServerScriptService/Modules/Utilities/formatMoney")

-- Newest last. Amount is negative when money went out.
export type Entry = { Time: number, Text: string, Amount: number }
export type Account = { Cash: number, Bank: number, History: { Entry } }
export type Config = {
	-- The player's saved account, or nil while it can't be changed.
	GetAccount: (player: Player) -> Account?,
	Notify: (player: Player, message: string) -> (),
	-- Called for both players after money moves between them.
	OnTransferred: (player: Player) -> (),
}

-- Far above any price, and small enough that adding to it stays exact.
const MAX_BALANCE = 1e9
const MAX_HISTORY = 25
const ATM_DISTANCE = 16

local Module = {}

local config = nil :: Config?
local openAtms = {} :: { [Player]: Vector3? }
local limiter = RateLimiter.new(10)

local function getConfig(): Config
	if not config then
		error("CurrencyServerService:Configure must be called first")
	end
	return config
end

-- Rejects fractions, NaN, and amounts below one.
local function isAmount(amount: number): boolean
	return amount >= 1 and amount <= MAX_BALANCE and amount % 1 == 0
end

local function commit(
	player: Player,
	account: Account,
	change: { Cash: number?, Bank: number? },
	text: string,
	amount: number
)
	account.Cash += change.Cash or 0
	account.Bank += change.Bank or 0
	table.insert(account.History, { Time = os.time(), Text = text, Amount = amount })
	if #account.History > MAX_HISTORY then
		table.remove(account.History, 1)
	end
	CurrencyNetwork.Changed:FireClient(player, account)
end

--[[
	Sets where accounts are kept. Call it once, from a setup's Init.
]]
function Module:Configure(newConfig: Config)
	config = newConfig
end

--[[
	Pays the player in cash. This is the only way money is made, and no client
	request reaches it.
]]
function Module:Grant(player: Player, amount: number, text: string): boolean
	local account = getConfig().GetAccount(player)
	if not account or not isAmount(amount) or account.Cash + amount > MAX_BALANCE then
		return false
	end
	commit(player, account, { Cash = amount }, text, amount)
	return true
end

--[[
	Sells something to the player. deliver hands it over and returns whether it
	could, and the player pays only if it did. It must not yield, or the money could
	be spent twice. Uses cash when there is enough, and otherwise the bank balance.
]]
function Module:Purchase(
	player: Player,
	price: number,
	text: string,
	deliver: () -> (boolean, string?)
): (boolean, string?)
	local account = getConfig().GetAccount(player)
	if not account or not isAmount(price) then
		return false, nil
	end
	local hasCash = account.Cash >= price
	if not hasCash and account.Bank < price then
		return false, `You need {formatMoney(price)}.`
	end
	local wasDelivered, problem = deliver()
	if not wasDelivered then
		return false, problem
	end
	commit(player, account, if hasCash then { Cash = -price } else { Bank = -price }, text, -price)
	return true, nil
end

--[[
	Lets the player bank while they stay near this position, and opens the ATM on
	their screen.
]]
function Module:OpenAtm(player: Player, position: Vector3)
	openAtms[player] = position
	Module:Refresh(player)
	CurrencyNetwork.AtmOpened:FireClient(player, position, ATM_DISTANCE)
end

-- The player's account when they are at an ATM and the amount is valid.
local function getAtAtm(player: Player, amount: number): (Account?, string?)
	if not Reach.isNear(player, openAtms[player], ATM_DISTANCE) then
		return nil, "You're too far from the ATM."
	end
	if not isAmount(amount) then
		return nil, "Enter a whole amount of $1 or more."
	end
	return getConfig().GetAccount(player), nil
end

function Module:Deposit(player: Player, amount: number): (boolean, string?)
	local account, problem = getAtAtm(player, amount)
	if not account then
		return false, problem
	end
	if account.Cash < amount then
		return false, "You don't have that much cash."
	end
	if account.Bank + amount > MAX_BALANCE then
		return false, "Your bank account is full."
	end
	commit(player, account, { Cash = -amount, Bank = amount }, "Deposit", amount)
	return true, nil
end

function Module:Withdraw(player: Player, amount: number): (boolean, string?)
	local account, problem = getAtAtm(player, amount)
	if not account then
		return false, problem
	end
	if account.Bank < amount then
		return false, "You don't have that much in the bank."
	end
	if account.Cash + amount > MAX_BALANCE then
		return false, "You can't carry that much cash."
	end
	commit(player, account, { Cash = amount, Bank = -amount }, "Withdrawal", -amount)
	return true, nil
end

--[[
	Sends money from one bank account to another. Both sides are checked before
	either changes and nothing in between yields, so money is never made or lost.
]]
function Module:Transfer(from: Player, to: Player, amount: number): (boolean, string?)
	local fromAccount, problem = getAtAtm(from, amount)
	if not fromAccount then
		return false, problem
	end
	local toAccount = getConfig().GetAccount(to)
	if from == to or not toAccount then
		return false, "You can't send money to them right now."
	end
	if fromAccount.Bank < amount then
		return false, "You don't have that much in the bank."
	end
	if toAccount.Bank + amount > MAX_BALANCE then
		return false, "Their bank account is full."
	end
	commit(from, fromAccount, { Bank = -amount }, `Sent to {to.DisplayName}`, -amount)
	commit(to, toAccount, { Bank = amount }, `From {from.DisplayName}`, amount)
	getConfig().OnTransferred(from)
	getConfig().OnTransferred(to)
	return true, nil
end

--[[
	Swaps cash between two players along with whatever deliver moves, all or nothing.
	deliver must not yield.
]]
function Module:Exchange(
	first: Player,
	firstCash: number,
	second: Player,
	secondCash: number,
	deliver: () -> (boolean, string?)
): (boolean, string?)
	local firstAccount, secondAccount =
		getConfig().GetAccount(first), getConfig().GetAccount(second)
	if first == second or not firstAccount or not secondAccount then
		return false, nil
	end
	for _, cash in { firstCash, secondCash } do
		if cash ~= 0 and not isAmount(cash) then
			return false, nil
		end
	end
	if firstAccount.Cash < firstCash or secondAccount.Cash < secondCash then
		return false, "Someone doesn't have that much cash anymore."
	end
	local change = secondCash - firstCash
	if firstAccount.Cash + change > MAX_BALANCE or secondAccount.Cash - change > MAX_BALANCE then
		return false, "Someone can't carry that much cash."
	end
	local wasDelivered, problem = deliver()
	if not wasDelivered then
		return false, problem
	end
	if change ~= 0 then
		commit(first, firstAccount, { Cash = change }, `Trade with {second.DisplayName}`, change)
		commit(second, secondAccount, { Cash = -change }, `Trade with {first.DisplayName}`, -change)
		getConfig().OnTransferred(first)
		getConfig().OnTransferred(second)
	end
	return true, nil
end

-- Sends the player their account. Call it once their save has loaded.
function Module:Refresh(player: Player)
	local account = getConfig().GetAccount(player)
	if account then
		CurrencyNetwork.Changed:FireClient(player, account)
	end
end

--[[
	Handles one request from a client. Nothing in it is trusted.
]]
function Module:HandleRequest(player: Player, action: unknown, amount: unknown, target: unknown)
	if not limiter:Allow(player) or typeof(amount) ~= "number" then
		return
	end
	local isDone, message = false, nil :: string?
	if action == "Deposit" then
		isDone, message = Module:Deposit(player, amount)
		message = if isDone then `Deposited {formatMoney(amount)}.` else message
	elseif action == "Withdraw" then
		isDone, message = Module:Withdraw(player, amount)
		message = if isDone then `Withdrew {formatMoney(amount)}.` else message
	elseif action == "Transfer" and typeof(target) == "Instance" and target:IsA("Player") then
		isDone, message = Module:Transfer(player, target, amount)
		if isDone then
			message = `Sent {formatMoney(amount)} to {target.DisplayName}.`
			getConfig().Notify(target, `{player.DisplayName} sent you {formatMoney(amount)}.`)
		end
	end
	if message then
		getConfig().Notify(player, message)
	end
end

function Module:Start()
	CurrencyNetwork.Request.OnServerEvent:Connect(function(player, action, amount, target)
		Module:HandleRequest(player, action, amount, target)
	end)
	Players.PlayerRemoving:Connect(function(player)
		openAtms[player] = nil
	end)
end

return Module

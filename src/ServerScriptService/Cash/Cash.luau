local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.Cash)
local Passes = require(ReplicatedStorage.Config.Passes)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local BALANCE_ATTRIBUTE = "Cash"
local DOUBLE_ATTRIBUTE = "DoubleCash"
local DAY_SECONDS = 86400

local changedRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Cash_Changed") :: RemoteEvent

local Cash = {}

local earning: { [Player]: number } = {}
local lastPaid: { [Player]: { [string]: number } } = {}
local activeAt: { [Player]: number } = {}

local function change(player: Player, amount: number, reason: string?): boolean
	local balance = Profiles.changeCash(player, amount)
	if not balance then
		return false
	end
	player:SetAttribute(BALANCE_ATTRIBUTE, balance)
	changedRemote:FireClient(player, amount, reason)
	return true
end

local function lump(player: Player, kind: string, gapKey: string?)
	local info = Config.Lumps[kind]
	if gapKey then
		local paid = lastPaid[player] or {}
		local now = os.clock()
		if now - (paid[gapKey] or -math.huge) < info.gap then
			return
		end
		paid[gapKey] = now
		lastPaid[player] = paid
	end
	change(player, info.amount, info.text)
end

function Cash.spend(player: Player, amount: number): boolean
	return change(player, -amount)
end

function Cash.bought(player: Player, amount: number): boolean
	return change(player, amount, Config.PackText)
end

function Cash.adjust(player: Player, amount: number, reason: string): boolean
	local balance = Profiles.cashOf(player)
	return balance ~= nil and change(player, math.max(amount, -balance), reason)
end

function Cash.canAfford(player: Player, amount: number): boolean
	local balance = Profiles.cashOf(player)
	return balance ~= nil and balance >= amount
end

function Cash.wonGame(player: Player)
	lump(player, "Win", "Win")
end

function Cash.drinkFinished(makerId: number, drinker: Player, ounces: number)
	local maker = Players:GetPlayerByUserId(makerId)
	if maker and maker ~= drinker and ounces >= Config.Lumps.Drink.leastOunces then
		lump(maker, "Drink", `Drink{drinker.UserId}`)
	end
end

function Cash.touch(player: Player)
	activeAt[player] = os.clock()
end

function Cash.isActive(player: Player): boolean
	return os.clock() - (activeAt[player] or -math.huge) < Config.IdleSeconds
end

function Cash.work(player: Player, kind: string, seconds: number)
	if player.Parent and Cash.isActive(player) then
		local factor = if player:GetAttribute(DOUBLE_ATTRIBUTE) then Passes.DoubleCash.Factor else 1
		earning[player] = (earning[player] or 0) + Config.PerMinute[kind] * factor * seconds / 60
	end
end

function Cash.payOut(player: Player)
	local owed = math.floor((earning[player] or 0) + 0.5)
	if owed > 0 and change(player, owed) then
		earning[player] -= owed
	end
end

function Cash.welcome(player: Player)
	local balance = Profiles.cashOf(player)
	if not balance then
		return
	end
	player:SetAttribute(BALANCE_ATTRIBUTE, balance)
	if Profiles.claimDay(player, os.time() // DAY_SECONDS) then
		lump(player, "Daily")
	end
end

function Cash.forget(player: Player)
	earning[player] = nil
	lastPaid[player] = nil
	activeAt[player] = nil
end

return Cash

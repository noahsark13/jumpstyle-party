local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Analytics = require(ServerScriptService.Profiles.Analytics)
local BoughtNews = require(ServerScriptService.Shop.BoughtNews)
local Config = require(ReplicatedStorage.Config.Cash)
local LoadGate = require(ServerScriptService.Profiles.LoadGate)
local Passes = require(ReplicatedStorage.Config.Passes)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local BALANCE_ATTRIBUTE = "Cash"
local DOUBLE_ATTRIBUTE = "DoubleCash"
local DAY_SECONDS = 86400
local GAMEPLAY = Enum.AnalyticsEconomyTransactionType.Gameplay.Name
local SHOP = Enum.AnalyticsEconomyTransactionType.Shop.Name
local IAP = Enum.AnalyticsEconomyTransactionType.IAP.Name
local TIMED = Enum.AnalyticsEconomyTransactionType.TimedReward.Name
local GIFT = "Gift"

local changedRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Cash_Changed") :: RemoteEvent

local Cash = {}

local earning: { [Player]: number } = {}
local lastPaid: { [Player]: { [string]: number } } = {}
local activeAt: { [Player]: number } = {}
local gaveAt: { [Player]: number } = {}

local function change(player: Player, amount: number, reason: string?, kind: string, item: string): boolean
	local balance = Profiles.changeCash(player, amount)
	if not balance then
		return false
	end
	player:SetAttribute(BALANCE_ATTRIBUTE, balance)
	changedRemote:FireClient(player, amount, reason)
	if amount ~= 0 then
		Analytics.cash(player, amount, balance, kind, item)
	end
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
	change(player, info.amount, info.text, GAMEPLAY, kind)
end

function Cash.spend(player: Player, amount: number, item: string): boolean
	local paid = change(player, -amount, nil, SHOP, item)
	if paid then
		BoughtNews.tell(player)
	end
	return paid
end

function Cash.bought(player: Player, amount: number, item: string): boolean
	return change(player, amount, Config.PackText, IAP, item)
end

function Cash.friendsJoined(player: Player, count: number): boolean
	return change(player, Config.Invite.Amount * count, Config.Invite.Text, GAMEPLAY, "FriendJoined")
end

function Cash.adjust(player: Player, amount: number, reason: string, kind: string, item: string): boolean
	local balance = Profiles.cashOf(player)
	return balance ~= nil and change(player, math.max(amount, -balance), reason, kind, item)
end

function Cash.canAfford(player: Player, amount: number): boolean
	local balance = Profiles.cashOf(player)
	return balance ~= nil and balance >= amount
end

function Cash.give(giver: Player, taker: Player, amount: number): string?
	local rules = Config.Give
	local day = os.time() // DAY_SECONDS
	local from, to = Profiles.giftsOf(giver, day), Profiles.giftsOf(taker, day)
	if not from or not to or not Cash.canAfford(giver, amount) then
		return rules.ShortText
	elseif os.clock() - (gaveAt[giver] or -math.huge) < rules.GapSeconds then
		return rules.WaitText
	elseif from.given + amount > rules.MostGivenADay then
		return rules.GivenText
	elseif to.taken + amount > rules.MostTakenADay then
		return rules.TakenText
	elseif not change(giver, -amount, string.format(rules.ToText, taker.DisplayName), GIFT, "Given") then
		return rules.ShortText
	end
	gaveAt[giver] = os.clock()
	from.given += amount
	to.taken += amount
	change(taker, amount, string.format(rules.FromText, giver.DisplayName), GIFT, "Received")
	task.spawn(Profiles.save, giver)
	task.spawn(Profiles.save, taker)
	return nil
end

function Cash.wonGame(player: Player)
	lump(player, "Win", "Win")
end

function Cash.drinkTaken(makerId: number, taker: Player, ounces: number)
	local maker = Players:GetPlayerByUserId(makerId)
	if maker and maker ~= taker and ounces >= Config.Lumps.Drink.leastOunces then
		lump(maker, "Drink", `Drink{taker.UserId}`)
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
	if owed > 0 and change(player, owed, nil, TIMED, "HangingOut") then
		earning[player] -= owed
	end
end

function Cash.welcome(player: Player)
	local balance = Profiles.cashOf(player)
	if not balance then
		return
	end
	player:SetAttribute(BALANCE_ATTRIBUTE, balance)
	LoadGate.done(player, "Cash")
end

function Cash.forget(player: Player)
	earning[player] = nil
	lastPaid[player] = nil
	activeAt[player] = nil
	gaveAt[player] = nil
end

return Cash

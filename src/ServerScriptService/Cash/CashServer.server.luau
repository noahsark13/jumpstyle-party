local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Cash = require(script.Parent.Cash)
local Config = require(ReplicatedStorage.Config.Cash)
local Purchases = require(ServerScriptService.Shop.Purchases)

local TICK_SECONDS = 1

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local activeRemote = remotes:WaitForChild("Cash_Active") :: RemoteEvent
local buyRemote = remotes:WaitForChild("Cash_Buy") :: RemoteEvent

for _, id in Config.Packs.Order do
	Purchases.onBought(id, function(player: Player): boolean
		return Cash.bought(player, Config.Packs[id].Amount, id)
	end)
end

activeRemote.OnServerEvent:Connect(Cash.touch)
buyRemote.OnServerEvent:Connect(function(player: Player, id: any)
	if type(id) == "string" and table.find(Config.Packs.Order, id) then
		Purchases.prompt(player, id)
	end
end)
Players.PlayerRemoving:Connect(Cash.forget)

local sincePaid = 0
while true do
	local elapsed = task.wait(TICK_SECONDS)
	sincePaid += elapsed
	local payNow = sincePaid >= Config.PayEverySeconds
	for _, player in Players:GetPlayers() do
		Cash.welcome(player)
		Cash.work(player, "Club", elapsed)
		if payNow then
			Cash.payOut(player)
		end
	end
	if payNow then
		sincePaid = 0
	end
end

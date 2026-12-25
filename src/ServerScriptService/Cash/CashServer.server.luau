local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cash = require(script.Parent.Cash)
local Config = require(ReplicatedStorage.Config.Cash)

local TICK_SECONDS = 1

local activeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Cash_Active") :: RemoteEvent

activeRemote.OnServerEvent:Connect(Cash.touch)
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

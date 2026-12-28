--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.Doors).StaffRanks
local Ranks = require(ServerScriptService.Admin.Ranks)

local function hand(player: Player)
	local rank = Ranks.get(player)
	if not rank then
		return
	end
	for key, least in Config do
		if rank >= least then
			player:SetAttribute(key, true)
		end
	end
end

Players.PlayerAdded:Connect(hand)
for _, player in Players:GetPlayers() do
	task.spawn(hand, player)
end

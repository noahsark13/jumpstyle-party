--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Analytics = require(ServerScriptService.Profiles.Analytics)

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Shop_Bought") :: RemoteEvent

local BoughtNews = {}

function BoughtNews.tell(player: Player)
	remote:FireClient(player)
	Analytics.bought(player)
end

return BoughtNews

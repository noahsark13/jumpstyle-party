local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Analytics = require(ServerScriptService.Profiles.Analytics)
local Config = require(ServerScriptService.Profiles.AnalyticsConfig)
local Shop = require(ReplicatedStorage.Config.Shop)

local FUNNEL = "Shop"

local seenRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Shop_Seen") :: RemoteEvent

local opens: { [Player]: number } = {}
local shortages: { [Player]: number } = {}

local function within(counts: { [Player]: number }, player: Player, most: number): boolean
	local count = (counts[player] or 0) + 1
	counts[player] = count
	return count <= most
end

local Steps = {}

function Steps.Opened(player: Player, tab: string)
	if within(opens, player, Config.MostShopOpens) then
		Analytics.begin(player, FUNNEL, tab)
	end
end

function Steps.Browsed(player: Player)
	Analytics.step(player, FUNNEL, "Browsed")
end

function Steps.Tried(player: Player)
	Analytics.step(player, FUNNEL, "Browsed")
	Analytics.step(player, FUNNEL, "Pressed Buy")
end

function Steps.Short(player: Player, tab: string)
	if within(shortages, player, Config.MostShortages) then
		Analytics.event(player, "NotEnoughCash", 1, tab)
	end
end

seenRemote.OnServerEvent:Connect(function(player: Player, step: any, tab: any)
	local act = type(step) == "string" and Steps[step]
	if act and type(tab) == "string" and table.find(Shop.Tabs, tab) then
		act(player, tab)
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	opens[player] = nil
	shortages[player] = nil
end)

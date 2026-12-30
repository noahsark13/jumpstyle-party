local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local AdminConfig = require(ServerScriptService.Admin.AdminConfig)
local Goals = require(ReplicatedStorage.Config.Goals)
local Profiles = require(ServerScriptService.Profiles.Profiles)
local Ranks = require(ServerScriptService.Admin.Ranks)
local Titles = require(ReplicatedStorage.Config.Titles)

local EarnedTitles = {}

local function isMaxed(claimed: { [string]: number }, id: string): boolean
	return (claimed[id] or 0) >= #Goals.Achievements[id].Tiers
end

local function hasAll(claimed: { [string]: number }): boolean
	for _, id in Goals.Achievements.Order do
		if not isMaxed(claimed, id) then
			return false
		end
	end
	return true
end

function EarnedTitles.refresh(player: Player)
	local goals = Profiles.goalsOf(player)
	if not goals then
		return
	end
	local isOwner = player:GetAttribute(Titles.Items.Owner.Attribute) == true
	for _, item in Titles.Items do
		if item.Achievement then
			player:SetAttribute(item.Attribute, isOwner or isMaxed(goals.claimed, item.Achievement))
		end
	end
	player:SetAttribute(Titles.Items.Legend.Attribute, isOwner or hasAll(goals.claimed))
end

function EarnedTitles.checkOwner(player: Player)
	local rank = Ranks.get(player)
	if rank then
		player:SetAttribute(Titles.Items.Owner.Attribute, rank >= AdminConfig.LeastRank)
		EarnedTitles.refresh(player)
	end
end

return EarnedTitles

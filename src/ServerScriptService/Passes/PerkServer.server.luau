local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.Passes)
local Grants = require(ServerScriptService.Shop.Grants)
local Passes = require(script.Parent.Passes)
local Profiles = require(ServerScriptService.Profiles.Profiles)
local Titles = require(ReplicatedStorage.Config.Titles)

local TITLE = "Title"
local NO_TITLE = "None"

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local REMOTES = {
	Vip = remotes:WaitForChild("Vip_Buy"),
	DJ = remotes:WaitForChild("DJPass_Buy"),
	DoubleCash = remotes:WaitForChild("DoubleCash_Buy"),
}

for id, remote in REMOTES do
	local info = Config[id]
	local function give(player: Player, isNew: boolean?)
		if isNew and Titles.Items[id] then
			Profiles.setTitle(player, player:GetAttribute(TITLE) or NO_TITLE)
		end
		player:SetAttribute(id, true)
	end

	Passes.watch(info.PassId, give)
	remote.OnServerEvent:Connect(function(player: Player)
		if not player:GetAttribute(id) then
			Passes.prompt(player, info.PassId, give)
		end
	end)
	Grants.add(id, info.Name, function(player: Player): (boolean, string?)
		if player:GetAttribute(id) then
			return false, `{player.DisplayName} already has that`
		end
		give(player, true)
		return true, nil
	end)
end

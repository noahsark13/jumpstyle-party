local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Config.Group)
local Grants = require(ServerScriptService.Shop.Grants)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local MEMBER = "GroupMember"
local ENTERED_AT = "EnteredAt"
local WAIT_STEP = 1

local joinedRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Group_Joined") :: RemoteEvent
local askedAt: { [Player]: number } = {}

local function isWinter(): boolean
	return Config.WinterMonths[os.date("!*t").month] == true
end

local function giveWinterItem(player: Player)
	while player.Parent and not (player:GetAttribute(ENTERED_AT) and player.Character and Profiles.isLoaded(player)) do
		task.wait(WAIT_STEP)
	end
	for _, entry in Grants.all() do
		if entry.id == Config.WinterItem then
			while player.Parent and isWinter() do
				local owned = Profiles.partyItemsOf(player)
				if owned and (owned[entry.id] or 0) > 0 or entry.give(player, entry.id) then
					return
				end
				task.wait(WAIT_STEP)
			end
			return
		end
	end
end

local function welcome(player: Player)
	if not player:GetAttribute(MEMBER) then
		player:SetAttribute(MEMBER, true)
		giveWinterItem(player)
	end
end

local function check(player: Player)
	for _ = 1, Config.RankAttempts do
		local ok, isMember = pcall(player.IsInGroupAsync, player, Config.Id)
		if not player.Parent then
			return
		elseif ok then
			if isMember then
				welcome(player)
			else
				player:SetAttribute(MEMBER, false)
			end
			return
		end
		warn(`[Group] Check failed: {isMember}`)
		task.wait(Config.RankRetrySeconds)
	end
end

local function isListed(player: Player): boolean
	local ok, groups = pcall(GroupService.GetGroupsAsync, GroupService, player.UserId)
	if not ok then
		warn(`[Group] List failed: {groups}`)
		return false
	end
	for _, group in groups do
		if group.Id == Config.Id then
			return true
		end
	end
	return false
end

joinedRemote.OnServerEvent:Connect(function(player: Player)
	local now = os.clock()
	if player:GetAttribute(MEMBER) or now - (askedAt[player] or -math.huge) < Config.AskGap then
		return
	end
	askedAt[player] = now
	for _ = 1, Config.JoinChecks do
		if not player.Parent or player:GetAttribute(MEMBER) then
			return
		elseif isListed(player) then
			welcome(player)
			return
		end
		task.wait(Config.JoinCheckSeconds)
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	askedAt[player] = nil
end)
Players.PlayerAdded:Connect(check)
for _, player in Players:GetPlayers() do
	task.spawn(check, player)
end

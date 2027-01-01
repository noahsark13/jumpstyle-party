local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Cash = require(script.Parent.Cash)
local Profiles = require(ServerScriptService.Profiles.Profiles)

local STORE_NAME = "InviteRewards_v1"
local STUDIO_SCOPE = "studio"
local LIVE_SCOPE = "global"
local ENTERED_AT = "EnteredAt"
local WAIT_STEP = 1

local store = DataStoreService:GetDataStore(STORE_NAME, if RunService:IsStudio() then STUDIO_SCOPE else LIVE_SCOPE)

local function keyFor(userId: number): string
	return "u_" .. userId
end

local function keepForLater(userId: number, count: number)
	local ok, err = pcall(function()
		store:UpdateAsync(keyFor(userId), function(old: any)
			return (if type(old) == "number" then old else 0) + count, { userId }
		end)
	end)
	if not ok then
		warn(`[Invites] Couldn't keep a reward for {userId}: {err}`)
	end
end

local function collect(player: Player)
	local waiting = 0
	local ok, err = pcall(function()
		store:UpdateAsync(keyFor(player.UserId), function(old: any)
			waiting = if type(old) == "number" then old else 0
			return if waiting > 0 then 0 else nil, { player.UserId }
		end)
	end)
	if not ok then
		warn(`[Invites] Couldn't check rewards for {player.UserId}: {err}`)
	elseif waiting > 0 and not Cash.friendsJoined(player, waiting) then
		keepForLater(player.UserId, waiting)
	end
end

local function creditInviter(friend: Player)
	local inviterId = friend:GetJoinData().ReferredByPlayerId
	if type(inviterId) ~= "number" or inviterId == 0 or inviterId == friend.UserId then
		return
	end
	if not Profiles.markInvited(friend, inviterId) then
		return
	end
	local inviter = Players:GetPlayerByUserId(inviterId)
	if not inviter or not Cash.friendsJoined(inviter, 1) then
		keepForLater(inviterId, 1)
	end
	Profiles.save(friend)
end

local function welcome(player: Player)
	while player.Parent and not (player:GetAttribute(ENTERED_AT) and Profiles.isLoaded(player)) do
		task.wait(WAIT_STEP)
	end
	if player.Parent then
		collect(player)
		creditInviter(player)
	end
end

Players.PlayerAdded:Connect(welcome)
for _, player in Players:GetPlayers() do
	task.spawn(welcome, player)
end

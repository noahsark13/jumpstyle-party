local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local TRIES = 20
local RETRY_SECONDS = 1

local BlockedUsers = {}

local blocked: { [number]: boolean } = {}

local function core(name: string): any
	for _ = 1, TRIES do
		local ok, value = pcall(function()
			return StarterGui:GetCore(name)
		end)
		if ok then
			return value
		end
		task.wait(RETRY_SECONDS)
	end
	warn(`[Reports] {name} isn't available`)
	return nil
end

local function follow(name: string, value: boolean)
	local event = core(name)
	if event then
		event.Event:Connect(function(other: Player)
			blocked[other.UserId] = value or nil
		end)
	end
end

function BlockedUsers.has(userId: number?): boolean
	return userId ~= nil and blocked[userId] == true
end

if Players.LocalPlayer.UserId > 0 then
	task.spawn(function()
		for _, userId in core("GetBlockedUserIds") or {} do
			blocked[userId] = true
		end
	end)
end
task.spawn(follow, "PlayerBlockedEvent", true)
task.spawn(follow, "PlayerUnblockedEvent", false)

return BlockedUsers

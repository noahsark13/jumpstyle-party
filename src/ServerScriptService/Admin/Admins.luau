--!strict
local Config = require(script.Parent.AdminConfig)

local Admins = {}

local known: { [Player]: boolean } = {}

function Admins.is(player: Player): boolean
	return known[player] == true
end

function Admins.learn(player: Player): boolean
	if known[player] or table.find(Config.UserIds, player.UserId) then
		known[player] = true
		return true
	end
	for _ = 1, Config.RankAttempts do
		local ok, rank = pcall(function()
			return player:GetRankInGroupAsync(Config.GroupId)
		end)
		if not player.Parent then
			return false
		elseif ok then
			known[player] = rank >= Config.LeastRank
			return known[player]
		end
		warn(`[Admin] Group check failed: {rank}`)
		task.wait(Config.RankRetrySeconds)
	end
	return false
end

function Admins.forget(player: Player)
	known[player] = nil
end

return Admins

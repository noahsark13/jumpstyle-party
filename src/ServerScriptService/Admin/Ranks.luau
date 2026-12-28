--!strict
local Config = require(script.Parent.AdminConfig)

local Ranks = {}

function Ranks.get(player: Player): number?
	for _ = 1, Config.RankAttempts do
		local ok, rank = pcall(function()
			return player:GetRankInGroupAsync(Config.GroupId)
		end)
		if not player.Parent then
			return nil
		elseif ok then
			return rank
		end
		warn(`[Admin] Group check failed: {rank}`)
		task.wait(Config.RankRetrySeconds)
	end
	return nil
end

return Ranks

--!strict
local Config = require(script.Parent.AdminConfig)
local Ranks = require(script.Parent.Ranks)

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
	local rank = Ranks.get(player)
	if rank then
		known[player] = rank >= Config.LeastRank
	end
	return known[player] == true
end

function Admins.forget(player: Player)
	known[player] = nil
end

return Admins

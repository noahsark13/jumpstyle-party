--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))
local Drinks = require(script.Parent:WaitForChild("Drinks"))

local GlassRules = {
	PREPARING = "Preparing",
	SERVED = "Served",
	TAKEN = "Taken",
}

function GlassRules.isEmpty(glass: Instance): boolean
	return Drinks.total(Drinks.decode(glass:GetAttribute("Layers") :: string?)) <= Config.EmptyOunces
end

function GlassRules.isMaker(player: Player, glass: Instance): boolean
	return glass:GetAttribute("State") == GlassRules.PREPARING and glass:GetAttribute("Owner") == player.UserId
end

function GlassRules.isFinished(glass: Instance): boolean
	return glass:GetAttribute("State") == GlassRules.TAKEN and GlassRules.isEmpty(glass)
end

function GlassRules.canTake(player: Player, glass: Instance, staff: boolean): boolean
	local state = glass:GetAttribute("State")
	if state == GlassRules.PREPARING then
		return GlassRules.isMaker(player, glass)
	elseif state == GlassRules.TAKEN then
		return glass:GetAttribute("Drinker") == player.UserId or (staff and GlassRules.isFinished(glass))
	end
	return true
end

return GlassRules

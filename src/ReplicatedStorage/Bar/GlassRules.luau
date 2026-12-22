--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))
local Drinks = require(script.Parent:WaitForChild("Drinks"))
local TableShare = require(script.Parent:WaitForChild("TableShare"))

local GlassRules = {
	PREPARING = "Preparing",
	SERVED = "Served",
	TAKEN = "Taken",
	OPEN = "Open",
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

function GlassRules.takesExtra(kind: string, extra: string): boolean
	return not (Config.Glasses[kind].shaker and Config.Extras[extra].fruit)
end

function GlassRules.canPour(player: Player, glass: Instance, source: Instance?): boolean
	if GlassRules.isMaker(player, glass) then
		return true
	end
	local carried = source ~= nil and source:GetAttribute("Carrier") == player.UserId
	local id = source and source:GetAttribute(TableShare.ATTRIBUTE)
	if not id and not carried then
		return false
	elseif glass:GetAttribute("State") == GlassRules.OPEN then
		return glass:GetAttribute(TableShare.ATTRIBUTE) == (id or TableShare.orderTableOf(player))
	end
	return GlassRules.isFinished(glass)
		or (glass:GetAttribute("State") == GlassRules.TAKEN and glass:GetAttribute("Drinker") == player.UserId)
end

function GlassRules.canTake(player: Player, glass: Instance, staff: boolean): boolean
	local state = glass:GetAttribute("State")
	if state == GlassRules.PREPARING then
		return GlassRules.isMaker(player, glass)
	elseif state == GlassRules.OPEN then
		return TableShare.canUse(player, glass)
	elseif state == GlassRules.TAKEN then
		return glass:GetAttribute("Drinker") == player.UserId or (staff and GlassRules.isFinished(glass))
	end
	return true
end

return GlassRules

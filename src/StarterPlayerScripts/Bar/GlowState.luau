--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("ChampagneGlow"))

local GlowState = {}

function GlowState.of(player: Player): (number, any, number)
	local untilTime = player:GetAttribute("GlowUntil") :: number?
	local level = player:GetAttribute("Glow") :: number?
	if not untilTime or not level then
		return 0, nil, 0
	end
	local left = untilTime - Workspace:GetServerTimeNow()
	if left <= 0 then
		return 0, nil, 0
	end
	local tier = (Config.Tiers :: any)[player:GetAttribute("GlowTier") :: string]
	return level * math.min(1, left / Config.FadeSeconds), tier, left
end

function GlowState.color(colors: { Color3 }, phase: number): Color3
	local at = phase % #colors
	local index = math.floor(at)
	return colors[index + 1]:Lerp(colors[(index + 1) % #colors + 1], at - index)
end

return GlowState

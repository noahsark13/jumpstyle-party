--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.ChampagneGlow)
local Drinks = require(ReplicatedStorage.Bar.Drinks)

type State = { tier: string, ounces: number, untilTime: number }

local ChampagneGlow = {}

local tiers: { [string]: any } = Config.Tiers
local states: { [Player]: State } = {}

local function levelOf(state: State): number
	local built = math.min(1, state.ounces / Config.FullOunces)
	return tiers[state.tier].power * (Config.FirstSip + (1 - Config.FirstSip) * built)
end

function ChampagneGlow.drink(player: Player, taken: { Drinks.Layer })
	local best, poured = nil, 0
	for ingredient, ounces in Drinks.amounts(taken) do
		local tier = tiers[ingredient]
		if tier then
			poured += ounces
			if not best or tier.power > tiers[best].power then
				best = ingredient
			end
		end
	end
	if not best then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local state = states[player]
	if not state or now >= state.untilTime then
		state = { tier = best, ounces = 0, untilTime = 0 }
		states[player] = state
	elseif tiers[best].power < tiers[state.tier].power then
		return
	elseif best ~= state.tier then
		state.ounces *= tiers[state.tier].power / tiers[best].power
		state.tier = best
	end
	state.ounces = math.min(Config.FullOunces, state.ounces + poured)
	state.untilTime = now + tiers[best].seconds
	player:SetAttribute("GlowTier", best)
	player:SetAttribute("Glow", levelOf(state))
	player:SetAttribute("GlowUntil", state.untilTime)
end

Players.PlayerRemoving:Connect(function(player)
	states[player] = nil
end)

return ChampagneGlow

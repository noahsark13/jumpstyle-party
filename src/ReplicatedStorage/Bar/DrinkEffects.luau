--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local configs = ReplicatedStorage:WaitForChild("Config")
local BarAreas = require(script.Parent:WaitForChild("BarAreas"))
local Bartending = require(configs:WaitForChild("Bartending"))
local Drinking = require(configs:WaitForChild("Drinking"))
local Drinks = require(script.Parent:WaitForChild("Drinks"))

local Timing = Drinking.Timing
local SPECIAL_STRIDE = 5

export type Result = { effect: string, seconds: number, ounces: number }

local DrinkEffects = {}

local recipes: { [string]: any } = {}
for _, recipe in Bartending.Recipes do
	recipes[recipe.name] = recipe
end

function DrinkEffects.recipe(name: string?): any
	return if name then recipes[name] else nil
end

function DrinkEffects.special(): string?
	if not Drinking.EffectsEnabled then
		return nil
	end
	local window = Workspace:GetServerTimeNow() // Drinking.Special.everySeconds
	local index = window * SPECIAL_STRIDE % #Bartending.Recipes + 1
	return Bartending.Recipes[index].name
end

function DrinkEffects.strength(layers: { Drinks.Layer }): number
	local pure = 0
	for _, layer in layers do
		local strength = Bartending.Ingredients[layer.ingredient].strength
		if strength then
			pure += strength * layer.ounces
		end
	end
	return pure
end

function DrinkEffects.sobering(layers: { Drinks.Layer }): number
	local points = 0
	for _, layer in layers do
		local sobers = Bartending.Ingredients[layer.ingredient].sobers
		if sobers then
			points += sobers * layer.ounces
		end
	end
	return points
end

local function strongest(layers: { Drinks.Layer }): any
	local best, most = nil, 0
	for ingredient, amount in Drinks.amounts(layers) do
		local info = Bartending.Ingredients[ingredient]
		local pure = if info.strength then info.strength * amount else 0
		if pure > most then
			best, most = info, pure
		end
	end
	return best
end

function DrinkEffects.of(
	kind: string,
	name: string?,
	perfect: boolean,
	ordered: boolean,
	layers: { Drinks.Layer }
): Result?
	if not Drinking.EffectsEnabled then
		return nil
	end
	local recipe = DrinkEffects.recipe(name)
	if recipe then
		local seconds = Timing.recipeSeconds
		if perfect then
			seconds *= Timing.perfect
		end
		if name == DrinkEffects.special() then
			seconds *= Timing.special
		end
		if ordered then
			seconds *= Timing.ordered
		end
		local poured = 0
		for _, part in recipe.parts do
			poured += part[2]
		end
		local ounces = math.min(poured, Bartending.Glasses[kind].capacity) * Timing.recipeShare
		return { effect = recipe.effect, seconds = seconds, ounces = ounces }
	end
	local base = strongest(layers)
	if not base then
		return nil
	end
	return {
		effect = base.effect,
		seconds = Timing.neatSeconds,
		ounces = if base.beer then Timing.beerOunces else Timing.neatOunces,
	}
end

function DrinkEffects.atBar(staffArea: BasePart, position: Vector3): boolean
	return BarAreas.isAtCounter(staffArea, position, Drinking.Orders)
end

function DrinkEffects.onBarStool(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	return seat ~= nil and string.find(seat.Name, Drinking.Orders.stool) ~= nil
end

function DrinkEffects.canOrder(player: Player, staffArea: BasePart, position: Vector3): boolean
	return DrinkEffects.onBarStool(player)
		or (player:GetAttribute("Order") ~= nil and DrinkEffects.atBar(staffArea, position))
end

return DrinkEffects

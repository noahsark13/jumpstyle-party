--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))

export type Layer = { ingredient: string, ounces: number }
export type Recipe = {
	name: string,
	glass: string,
	parts: { { any } },
	extras: { string },
	shaken: boolean?,
}

local Drinks = {}

function Drinks.decode(text: string?): { Layer }
	local layers: { Layer } = {}
	if text then
		for ingredient, ounces in string.gmatch(text, "(%a+):([%d%.]+)") do
			table.insert(layers, { ingredient = ingredient, ounces = tonumber(ounces) :: number })
		end
	end
	return layers
end

function Drinks.encode(layers: { Layer }): string
	local parts = table.create(#layers)
	for index, layer in layers do
		parts[index] = string.format("%s:%.3f", layer.ingredient, layer.ounces)
	end
	return table.concat(parts, ",")
end

function Drinks.total(layers: { Layer }): number
	local sum = 0
	for _, layer in layers do
		sum += layer.ounces
	end
	return sum
end

function Drinks.amounts(layers: { Layer }): { [string]: number }
	local amounts: { [string]: number } = {}
	for _, layer in layers do
		amounts[layer.ingredient] = (amounts[layer.ingredient] or 0) + layer.ounces
	end
	return amounts
end

function Drinks.add(layers: { Layer }, ingredient: string, ounces: number)
	local last = layers[#layers]
	if last and last.ingredient == ingredient then
		last.ounces += ounces
	else
		table.insert(layers, { ingredient = ingredient, ounces = ounces })
	end
end

function Drinks.drain(layers: { Layer }, ounces: number): { Layer }
	local total = Drinks.total(layers)
	local taken: { Layer } = {}
	if total <= 0 then
		return taken
	end
	local share = math.min(1, ounces / total)
	for index = #layers, 1, -1 do
		local layer = layers[index]
		table.insert(taken, { ingredient = layer.ingredient, ounces = layer.ounces * share })
		layer.ounces *= 1 - share
		if layer.ounces < 0.005 then
			table.remove(layers, index)
		end
	end
	return taken
end

function Drinks.blend(layers: { Layer }, incoming: { Layer })
	for _, layer in incoming do
		local match
		for _, existing in layers do
			if existing.ingredient == layer.ingredient then
				match = existing
				break
			end
		end
		if match then
			match.ounces += layer.ounces
		else
			table.insert(layers, { ingredient = layer.ingredient, ounces = layer.ounces })
		end
	end
end

function Drinks.color(layers: { Layer }): Color3
	local total = Drinks.total(layers)
	local red, green, blue = 0, 0, 0
	for _, layer in layers do
		local color = Config.Ingredients[layer.ingredient].color
		local share = layer.ounces / total
		red += color.R * share
		green += color.G * share
		blue += color.B * share
	end
	return Color3.new(red, green, blue)
end

function Drinks.isBeer(layers: { Layer }): boolean
	local beer = 0
	for _, layer in layers do
		if Config.Ingredients[layer.ingredient].beer then
			beer += layer.ounces
		end
	end
	return beer > Drinks.total(layers) / 2
end

function Drinks.glow(color: Color3): Color3
	local grey = color.R * 0.299 + color.G * 0.587 + color.B * 0.114
	local pale = color:Lerp(Color3.new(grey, grey, grey), Config.Glow.pale)
	return pale:Lerp(Color3.new(), 1 - Config.Glow.shade)
end

function Drinks.isSparkling(layers: { Layer }): boolean
	local sparkling = 0
	for _, layer in layers do
		if Config.Ingredients[layer.ingredient].sparkling then
			sparkling += layer.ounces
		end
	end
	return sparkling > Drinks.total(layers) / 2
end

local function matches(recipe: Recipe, amounts: { [string]: number }, total: number): boolean
	local wanted = 0
	for _, part in recipe.parts do
		wanted += part[2]
	end
	local known: { [string]: boolean } = {}
	for _, part in recipe.parts do
		local amount = amounts[part[1]] or 0
		known[part[1]] = true
		if amount <= 0 or math.abs(amount / total - part[2] / wanted) > Config.ShareTolerance then
			return false
		end
	end
	for ingredient, amount in amounts do
		if not known[ingredient] and amount / total > 1 - Config.PureShare then
			return false
		end
	end
	return true
end

function Drinks.needed(recipe: Recipe?, layers: { Layer }, ingredient: string): number?
	if not recipe then
		return nil
	end
	for _, part in recipe.parts do
		if part[1] == ingredient then
			return math.max(0, part[2] - (Drinks.amounts(layers)[ingredient] or 0))
		end
	end
	return nil
end

function Drinks.name(kind: string, layers: { Layer }, extras: { [string]: number }, shaken: boolean): (string, boolean)
	local total = Drinks.total(layers)
	if total <= 0 then
		return Config.Glasses[kind].name, false
	end
	local amounts = Drinks.amounts(layers)
	for ingredient, amount in amounts do
		if amount / total >= Config.PureShare then
			local info = Config.Ingredients[ingredient]
			if info.beer or info.sparkling or info.rate > 2 then
				return info.name, false
			elseif kind == "Shot" then
				return info.short .. " shot", false
			elseif extras.Ice and extras.Ice > 0 then
				return info.short .. " on the rocks", false
			end
			return info.short .. ", neat", false
		end
	end
	for _, recipe in Config.Recipes :: { Recipe } do
		if matches(recipe, amounts, total) then
			local perfect = recipe.glass == kind and (recipe.shaken == true) == shaken
			for _, extra in recipe.extras do
				if not extras[extra] or extras[extra] == 0 then
					perfect = false
				end
			end
			return recipe.name, perfect
		end
	end
	return Config.CustomName, false
end

return Drinks

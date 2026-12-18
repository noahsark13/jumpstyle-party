local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.JuiceBar)

local Drinks = {}

function Drinks.build(fruits: { string }, isJuice: boolean)
	local labels = {}
	local seen = {}
	local r, g, b = 0, 0, 0
	local count = 0
	for _, fruitName in fruits do
		local fruit = Config.Fruits[fruitName]
		if fruit then
			r += fruit.Color.R
			g += fruit.Color.G
			b += fruit.Color.B
			count += 1
			if not seen[fruit.Label] then
				seen[fruit.Label] = true
				table.insert(labels, fruit.Label)
			end
		end
	end
	count = math.max(count, 1)
	local drinkType = if isJuice then "Juice" else "Smoothie"
	return {
		Name = table.concat(labels, " & ") .. " " .. drinkType,
		Color = Color3.new(r / count, g / count, b / count),
		Type = drinkType,
	}
end

return Drinks

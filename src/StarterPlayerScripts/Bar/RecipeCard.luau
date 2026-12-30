local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))
local Drinks = require(ReplicatedStorage:WaitForChild("Bar"):WaitForChild("Drinks"))
local GlassRules = require(ReplicatedStorage.Bar:WaitForChild("GlassRules"))

local WHITE = Color3.fromRGB(245, 245, 247)
local MUTED = Color3.fromRGB(170, 170, 184)
local DONE = Color3.fromRGB(126, 217, 140)
local DONE_WITHIN = 0.02

local RecipeCard = {}
RecipeCard.__index = RecipeCard

function RecipeCard.new(card: Frame, template: Frame)
	return setmetatable({ card = card, template = template, rows = {} }, RecipeCard)
end

function RecipeCard.ounces(amount: number): string
	return (string.gsub(string.format("%.1f", amount), "%.0$", ""))
end

function RecipeCard.setRow(
	self: any,
	index: number,
	name: string,
	color: Color3?,
	amount: string,
	share: number?,
	done: boolean
)
	local row = self.rows[index]
	if not row then
		row = self.template:Clone()
		row.LayoutOrder = index
		row.Parent = self.card.Rows
		self.rows[index] = row
	end
	row.Visible = true
	row.Swatch.Visible = color ~= nil
	if color then
		row.Swatch.BackgroundColor3 = color
	end
	row.Label.Text = name
	row.Label.TextColor3 = if done then DONE else WHITE
	row.Amount.Text = amount
	row.Amount.TextColor3 = if done then DONE else MUTED
	row.Bar.Visible = share ~= nil
	if share then
		row.Bar.Fill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
		row.Bar.Fill.BackgroundColor3 = if done then DONE else WHITE
	end
end

function RecipeCard.trim(self: any, count: number)
	for index = count + 1, #self.rows do
		self.rows[index].Visible = false
	end
end

function RecipeCard.hide(self: any)
	self.card.Visible = false
end

function RecipeCard.showContents(self: any, glass: Instance)
	local layers = Drinks.decode(glass:GetAttribute("Layers"))
	local info = Config.Glasses[glass:GetAttribute("Kind")]
	self.card.Visible = true
	self.card.Stop.Visible = false
	self.card.Title.Text = glass:GetAttribute("Drink")
	self.card.Next.Text = `{RecipeCard.ounces(Drinks.total(layers))} of {info.capacity} oz`
	local index = 0
	local amounts = Drinks.amounts(layers)
	local seen = {}
	for _, layer in layers do
		if not seen[layer.ingredient] then
			seen[layer.ingredient] = true
			index += 1
			local ingredient = Config.Ingredients[layer.ingredient]
			local amount = `{RecipeCard.ounces(amounts[layer.ingredient])} oz`
			self:setRow(index, ingredient.short, ingredient.color, amount, nil, false)
		end
	end
	self:trim(index)
end

function RecipeCard.showRecipe(self: any, recipe: any, glass: Instance?, shaker: Instance?)
	local layers = {}
	local shaken = false
	for _, vessel in { glass or false, shaker or false } do
		if vessel then
			Drinks.blend(layers, Drinks.decode(vessel:GetAttribute("Layers")))
			shaken = shaken or vessel:GetAttribute("Shaken") == true
		end
	end
	local amounts = Drinks.amounts(layers)
	local glassName = Config.Glasses[recipe.glass].name
	local inShaker = shaker ~= nil and not GlassRules.isEmpty(shaker)
	local inGlass = glass ~= nil and not GlassRules.isEmpty(glass)
	local nextStep = nil
	if recipe.shaken and not shaker and not inGlass then
		nextStep = "Take a shaker"
	elseif shaker and shaker:GetAttribute("Holder") ~= 0 and not inShaker and not inGlass then
		nextStep = "Set the shaker down"
	elseif not glass then
		nextStep = `Take a {string.lower(glassName)}`
	end
	local index = 0
	for _, part in recipe.parts do
		index += 1
		local ingredient = Config.Ingredients[part[1]]
		local amount = amounts[part[1]] or 0
		local done = amount >= part[2] - DONE_WITHIN
		local wanted = RecipeCard.ounces(part[2])
		local text = if done or amount <= 0 then `{wanted} oz` else `{RecipeCard.ounces(amount)} / {wanted} oz`
		self:setRow(index, ingredient.short, ingredient.color, text, amount / part[2], done)
		if not done and not nextStep then
			nextStep = `Pour {string.lower(ingredient.short)}`
		end
	end
	if recipe.shaken then
		index += 1
		self:setRow(index, "Shake", nil, if shaken then "Done" else "", nil, shaken)
		if not nextStep and inShaker then
			nextStep = if shaken then `Pour it into the {string.lower(glassName)}` else "Shake it"
		end
	end
	for _, extra in recipe.extras do
		index += 1
		local done = glass ~= nil and (glass:GetAttribute(extra) or 0) > 0
		local name = Config.Extras[extra].name
		self:setRow(index, name, nil, if done then "Done" else "", nil, done)
		if not done and not nextStep then
			nextStep = `Add {string.lower(name)}`
		end
	end
	self:trim(index)
	self.card.Visible = true
	self.card.Stop.Visible = true
	self.card.Title.Text = recipe.name
	local lastStep = if glass and GlassRules.isSelfPoured(glass) then "Pick it up" else "Serve it"
	self.card.Next.Text = nextStep or lastStep
end

return RecipeCard

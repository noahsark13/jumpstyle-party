local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))
local Drinks = require(ReplicatedStorage:WaitForChild("Bar"):WaitForChild("Drinks"))
local GlassRules = require(ReplicatedStorage.Bar:WaitForChild("GlassRules"))

local WHITE = Color3.fromRGB(245, 245, 247)
local MUTED = Color3.fromRGB(170, 170, 184)
local DONE = Color3.fromRGB(150, 150, 162)
local DONE_WITHIN = 0.02
local DONE_SWATCH_FADE = 0.55
local ROW_HEIGHT = 24
local POURING_HEIGHT = 44
local POURING_LINE = 20
local LABEL_INDENT = 24

type Step = {
	text: string,
	done: boolean,
	color: Color3?,
	amount: string?,
	share: number?,
}

local RecipeCard = {}
RecipeCard.__index = RecipeCard

function RecipeCard.new(card: Frame, template: Frame)
	return setmetatable({ card = card, template = template, rows = {} }, RecipeCard)
end

function RecipeCard.ounces(amount: number): string
	return (string.gsub(string.format("%.1f", amount), "%.0$", ""))
end

local function titleCase(text: string): string
	return (string.gsub(text, "%f[%a]%l", string.upper))
end

local function rowAt(self: any, index: number)
	local row = self.rows[index]
	if not row then
		row = self.template:Clone()
		row.LayoutOrder = index
		row.Parent = self.card.Rows
		self.rows[index] = row
	end
	row.Visible = true
	return row
end

local function drawRow(row: any, step: Step, isCurrent: boolean, hasCheck: boolean)
	local pouring = isCurrent and step.share ~= nil and step.share > 0
	row.Size = UDim2.new(1, 0, 0, if pouring then POURING_HEIGHT else ROW_HEIGHT)
	row.Back.Visible = isCurrent
	row.Check.Visible = hasCheck
	row.Check.BackgroundTransparency = if step.done then 0 else 1
	row.Check.UIStroke.Enabled = not step.done
	row.Check.UIStroke.Color = if isCurrent then WHITE else DONE
	row.Check.Tick.Visible = step.done
	row.Label.Position = UDim2.fromOffset(if hasCheck then LABEL_INDENT else 0, 0)
	row.Label.Text = if step.done then `<s>{step.text}</s>` else step.text
	row.Label.TextColor3 = if step.done then DONE else WHITE
	row.Amount.Text = step.amount or ""
	row.Amount.TextColor3 = if step.done then DONE elseif isCurrent then WHITE else MUTED
	row.Amount.Position = UDim2.new(1, if pouring then 0 else -17, 0, if pouring then POURING_LINE else 0)
	row.Swatch.Visible = step.color ~= nil
	row.Swatch.BackgroundColor3 = step.color or WHITE
	row.Swatch.BackgroundTransparency = if step.done then DONE_SWATCH_FADE else 0
	row.Bar.Visible = pouring
	row.Bar.Fill.Size = UDim2.fromScale(math.clamp(step.share or 0, 0, 1), 1)
end

local function trim(self: any, count: number)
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
	self.card.Header.Title.Text = glass:GetAttribute("Drink")
	self.card.Header.Next.Text = `{RecipeCard.ounces(Drinks.total(layers))} / {info.capacity} oz`
	local index = 0
	local amounts = Drinks.amounts(layers)
	local seen = {}
	for _, layer in layers do
		if not seen[layer.ingredient] then
			seen[layer.ingredient] = true
			index += 1
			local ingredient = Config.Ingredients[layer.ingredient]
			drawRow(rowAt(self, index), {
				text = titleCase(ingredient.short),
				done = false,
				color = ingredient.color,
				amount = `{RecipeCard.ounces(amounts[layer.ingredient])} oz`,
			}, false, false)
		end
	end
	trim(self, index)
end

local function steps(recipe: any, glass: Instance?, shaker: Instance?): { Step }
	local list: { Step } = {}
	local glassLayers = if glass then Drinks.decode(glass:GetAttribute("Layers")) else {}
	local shakerLayers = if shaker then Drinks.decode(shaker:GetAttribute("Layers")) else {}
	local inGlass = Drinks.total(glassLayers)
	local inShaker = Drinks.total(shakerLayers)
	local poured = recipe.shaken and inGlass > Config.EmptyOunces and inShaker <= Config.EmptyOunces
	local glassName = Config.Glasses[recipe.glass].name

	if recipe.shaken then
		local carried = shaker ~= nil and shaker:GetAttribute("Holder") ~= 0 and inShaker <= Config.EmptyOunces
		table.insert(list, {
			text = if carried and not poured then "Set the Shaker Down" else "Take a Shaker",
			done = poured or (shaker ~= nil and not carried),
		})
	else
		table.insert(list, { text = `Take a {glassName}`, done = glass ~= nil })
	end

	local layers = {}
	Drinks.blend(layers, glassLayers)
	Drinks.blend(layers, shakerLayers)
	local amounts = Drinks.amounts(layers)
	for _, part in recipe.parts do
		local ingredient = Config.Ingredients[part[1]]
		local amount = amounts[part[1]] or 0
		local done = poured or amount >= part[2] - DONE_WITHIN
		local wanted = RecipeCard.ounces(part[2])
		table.insert(list, {
			text = `Pour {titleCase(ingredient.short)}`,
			done = done,
			color = ingredient.color,
			amount = if done or amount <= 0 then `{wanted} oz` else `{RecipeCard.ounces(amount)} / {wanted} oz`,
			share = amount / part[2],
		})
	end

	if recipe.shaken then
		local shaken = (glass ~= nil and glass:GetAttribute("Shaken") == true)
			or (shaker ~= nil and shaker:GetAttribute("Shaken") == true)
		table.insert(list, { text = "Shake", done = shaken })
		table.insert(list, {
			text = if glass then `Pour Into the {glassName}` else `Take a {glassName}`,
			done = poured,
			share = if poured or inGlass <= 0 then nil else inGlass / (inGlass + inShaker),
		})
	end

	for _, extra in recipe.extras do
		table.insert(list, {
			text = `Add {Config.Extras[extra].name}`,
			done = glass ~= nil and (glass:GetAttribute(extra) or 0) > 0,
		})
	end
	table.insert(list, {
		text = if glass and GlassRules.isSelfPoured(glass) then "Pick It Up" else "Serve",
		done = false,
	})
	return list
end

function RecipeCard.showRecipe(self: any, recipe: any, glass: Instance?, shaker: Instance?, limit: number?)
	local list = steps(recipe, glass, shaker)
	local finished = 0
	local current: number? = nil
	for index, step in list do
		if step.done then
			finished += 1
		elseif not current then
			current = index
		end
	end
	local shown = math.min(limit or #list, #list)
	local first = math.clamp((current or #list) - 1, 1, #list - shown + 1)
	for index = 1, shown do
		local at = first + index - 1
		drawRow(rowAt(self, index), list[at], at == current, true)
	end
	trim(self, shown)
	self.card.Visible = true
	self.card.Stop.Visible = true
	self.card.Header.Title.Text = recipe.name
	self.card.Header.Next.Text = `{finished} / {#list}`
end

return RecipeCard

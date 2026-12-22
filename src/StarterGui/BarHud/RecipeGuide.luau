local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))
local barModules = ReplicatedStorage:WaitForChild("Bar")
local Drinks = require(barModules:WaitForChild("Drinks"))
local GlassRules = require(barModules:WaitForChild("GlassRules"))

local SHAKER = "Shaker"
local EXTRA_MESHES = { Ice = "ice", Lime = "lime_core", Orange = "orange_rind", Cherry = "cherry" }

local RecipeGuide = {}
RecipeGuide.__index = RecipeGuide

function RecipeGuide.new(player: Player, stations: Instance, items: Instance, template: Highlight, parent: Instance)
	return setmetatable({
		player = player,
		stations = stations,
		items = items,
		template = template,
		parent = parent,
		highlights = {},
		working = {},
		recipe = nil,
	}, RecipeGuide)
end

function RecipeGuide.hide(self: any)
	for _, highlight in self.highlights do
		highlight.Enabled = false
		highlight.Adornee = nil
	end
end

function RecipeGuide.isWorking(self: any, glass: Instance?, kind: string): boolean
	return glass ~= nil
		and glass.Parent == self.items
		and glass:GetAttribute("Kind") == kind
		and GlassRules.isMaker(self.player, glass)
end

function RecipeGuide.track(self: any, kind: string, touched: { Instance }): Instance?
	for _, glass in touched do
		if self:isWorking(glass, kind) then
			self.working[kind] = glass
		end
	end
	if not self:isWorking(self.working[kind], kind) then
		self.working[kind] = nil
		for _, glass in self.items:GetChildren() do
			if self:isWorking(glass, kind) then
				self.working[kind] = glass
			end
		end
	end
	return self.working[kind]
end

function RecipeGuide.needs(self: any, touched: { Instance }): { [string]: string }
	local recipe = self.recipe
	local glass = self:track(recipe.glass, touched)
	local shaker = if recipe.shaken then self:track(SHAKER, touched) else nil
	local layers = {}
	local mixed = false
	for _, vessel in { glass or false, shaker or false } do
		if vessel then
			Drinks.blend(layers, Drinks.decode(vessel:GetAttribute("Layers")))
			mixed = mixed or vessel:GetAttribute("Drink") == recipe.name
		end
	end
	local needs = {}
	local shakerOut = shaker ~= nil and (shaker:GetAttribute("Holder") == 0 or not GlassRules.isEmpty(shaker))
	if not glass and (not recipe.shaken or shakerOut) then
		needs[recipe.glass] = "Glass"
	end
	if recipe.shaken and not shaker and (not glass or GlassRules.isEmpty(glass)) then
		needs[SHAKER] = "Glass"
	end
	local amounts = Drinks.amounts(layers)
	for _, part in recipe.parts do
		if not mixed and (amounts[part[1]] or 0) < part[2] * Config.PouredEnough then
			needs[part[1]] = "Ingredient"
		end
	end
	for _, extra in recipe.extras do
		local missing = if glass then (glass:GetAttribute(extra) or 0) == 0 else not recipe.shaken
		if missing then
			needs[extra] = "Extra"
		end
	end
	return needs
end

local function sourceAt(station: Instance, name: string, group: string): Instance?
	if group == "Glass" then
		return station.Glasses:FindFirstChild(name)
	elseif group == "Extra" then
		return station.Fit:FindFirstChild(EXTRA_MESHES[name])
	end
	local bottle = station.Bottles:FindFirstChild(name)
	return if bottle and bottle:GetAttribute("Holder") == 0 then bottle else nil
end

function RecipeGuide.nearestStations(self: any, from: Vector3): { Instance }
	local list = self.stations:GetChildren()
	table.sort(list, function(a, b)
		return (a.Extras.Tower.Position - from).Magnitude < (b.Extras.Tower.Position - from).Magnitude
	end)
	return list
end

function RecipeGuide.vessels(self: any): (Instance?, Instance?)
	local recipe = self.recipe
	local glass = self.working[recipe.glass]
	local shaker = if recipe.shaken then self.working[SHAKER] else nil
	return if self:isWorking(glass, recipe.glass) then glass else nil,
		if self:isWorking(shaker, SHAKER) then shaker else nil
end

function RecipeGuide.show(self: any, name: string, target: Instance?)
	local highlight = self.highlights[name]
	if not highlight then
		highlight = self.template:Clone()
		highlight.Name = name
		highlight.Parent = self.parent
		self.highlights[name] = highlight
	end
	highlight.Adornee = target
	highlight.Enabled = target ~= nil
end

function RecipeGuide.step(
	self: any,
	recipe: any,
	from: Vector3,
	held: Instance?,
	filling: Instance?,
	hovered: Instance?
)
	if recipe ~= self.recipe then
		self.recipe = recipe
		self.working = {}
		self:hide()
	end
	if not recipe then
		return
	end
	local touched = {}
	for _, vessel in { held or false, filling or false } do
		if vessel then
			table.insert(touched, vessel)
		end
	end
	local needs = self:needs(touched)
	if held then
		needs[held:GetAttribute("Ingredient") or held:GetAttribute("Extra") or ""] = nil
	end
	for name in self.highlights do
		if not needs[name] then
			self:show(name, nil)
		end
	end
	local stations = self:nearestStations(from)
	for name, group in needs do
		local target = nil
		for _, station in stations do
			target = sourceAt(station, name, group)
			if target then
				break
			end
		end
		self:show(name, if target ~= hovered then target else nil)
	end
end

return RecipeGuide

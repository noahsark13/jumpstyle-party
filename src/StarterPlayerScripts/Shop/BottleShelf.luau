local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Bartending = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))
local BottlePrice = require(ReplicatedStorage:WaitForChild("Bar"):WaitForChild("BottlePrice"))
local ItemView = require(script.Parent.ItemView)
local Service = require(ReplicatedStorage.Config:WaitForChild("BottleService"))
local ShopConfig = require(ReplicatedStorage.Config:WaitForChild("Shop"))

local SPREAD = 0.62
local FILL = 1.15
local FROM = Vector3.new(0, 0.05, -1)

local player = Players.LocalPlayer
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Bar_Action")
local stations = Workspace:WaitForChild("Club"):WaitForChild("Bar"):WaitForChild("Stations")
local tableBottles = ReplicatedStorage:WaitForChild("Barware"):WaitForChild("TableBottles")

local BottleShelf = {}

local glassCount = Service.GlassPick.start

local function show(view: ViewportFrame, choice): ItemView.Shot
	local shelf = stations:WaitForChild("Station_1"):WaitForChild("Bottles")
	local middle = (#choice.bottles + 1) / 2
	local tallest = 0
	for index, ingredient in choice.bottles do
		local sparkling = Service.Champagne.Bottles[ingredient]
		local source = if sparkling then tableBottles:WaitForChild(sparkling.model) else shelf:WaitForChild(ingredient)
		local model = source:Clone()
		model:PivotTo(CFrame.new((index - middle) * SPREAD, 0, 0))
		model.Parent = view
		tallest = math.max(tallest, source:GetAttribute("Height"))
	end
	return ItemView.frame(view, tallest * FILL, Vector3.yAxis * tallest / 2, FROM)
end

local function itemFor(tab: string, choice)
	local ingredient = Bartending.Ingredients[choice.id]
	local function order(robux: boolean)
		actionRemote:FireServer("OrderBottle", { id = choice.id, glasses = glassCount, robux = robux })
	end
	return {
		id = choice.id,
		short = choice.name or ingredient.short,
		name = choice.name or ingredient.name,
		about = choice.about,
		accent = choice.accent or ShopConfig.Accents[tab],
		price = function(): number
			return BottlePrice.of(player, choice.price)
		end,
		fullPrice = choice.price,
		product = if ShopConfig.Products[choice.id] then choice.id else nil,
		show = function(view: ViewportFrame): ItemView.Shot
			return show(view, choice)
		end,
		buy = function()
			order(false)
		end,
		buyRobux = function()
			order(true)
		end,
	}
end

function BottleShelf.items(tab: string)
	local items = {}
	for _, choice in Service.Menu do
		local sparkling = Service.Champagne.Bottles[choice.id] ~= nil
		if sparkling == (tab == "Champagne") then
			table.insert(items, itemFor(tab, choice))
		end
	end
	return items
end

function BottleShelf.start(controls: Frame, close: () -> ())
	local stepper = controls:WaitForChild("Glasses")
	local count = stepper:WaitForChild("Count")

	local function setGlasses(wanted: number)
		glassCount = math.clamp(wanted, Service.GlassPick.least, Service.GlassPick.most)
		count.Text = `{glassCount} {if glassCount == 1 then "glass" else "glasses"}`
	end

	stepper:WaitForChild("Minus").Activated:Connect(function()
		setGlasses(glassCount - 1)
	end)
	stepper:WaitForChild("Plus").Activated:Connect(function()
		setGlasses(glassCount + 1)
	end)
	controls:WaitForChild("Clear").Activated:Connect(function()
		actionRemote:FireServer("ClearTable")
		close()
	end)
	setGlasses(glassCount)
end

return BottleShelf

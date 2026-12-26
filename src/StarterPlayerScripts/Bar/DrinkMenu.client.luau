local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))
local DrinkEffects = require(ReplicatedStorage:WaitForChild("Bar"):WaitForChild("DrinkEffects"))
local Drinking = require(ReplicatedStorage.Config:WaitForChild("Drinking"))
local Drinks = require(ReplicatedStorage.Bar:WaitForChild("Drinks"))
local GlassShapes = require(ReplicatedStorage.Bar:WaitForChild("GlassShapes"))
local GlassView = require(script.Parent:WaitForChild("GlassView"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local RecipeCard = require(script.Parent:WaitForChild("RecipeCard"))

local IDLE = Color3.fromRGB(38, 38, 44)
local CHOSEN = Color3.fromRGB(88, 70, 190)
local SEND = Color3.fromRGB(245, 245, 247)
local SEND_TEXT = Color3.fromRGB(13, 13, 16)
local FULL_SIZE_HEIGHT = 440
local VIEW_FOV = 20
local VIEW_FILL = 1.5
local VIEW_RISE = 0.45

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("DrinkMenu")
local panel = gui:WaitForChild("Panel")
local scale = panel:WaitForChild("UIScale")
local header = panel:WaitForChild("Header")
local cards = panel:WaitForChild("Cards")
local detail = panel:WaitForChild("Detail")
local sendButton = detail:WaitForChild("Send")
local templates = gui:WaitForChild("Templates")
local cardTemplate = templates:WaitForChild("Card")
local partTemplate = templates:WaitForChild("Part")
local glassTemplates = ReplicatedStorage:WaitForChild("Barware"):WaitForChild("Glasses")
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Bar_Action")

local buttons = {}
local parts = {}
local chosen = Config.Recipes[1]

local function showDrink(view: ViewportFrame, recipe)
	view:ClearAllChildren()
	local model = glassTemplates:WaitForChild(recipe.glass):Clone()
	local layers = {}
	for _, part in recipe.parts do
		Drinks.add(layers, part[1], part[2])
	end
	model:SetAttribute("Kind", recipe.glass)
	model:SetAttribute("Layers", Drinks.encode(layers))
	for _, extra in recipe.extras do
		model:SetAttribute(extra, Config.Extras[extra].max)
	end
	model:PivotTo(CFrame.identity)
	model.Parent = view
	GlassView.new(model):step(1)
	local height = GlassShapes[recipe.glass].Rim.height
	local distance = VIEW_FILL / 2 / math.tan(math.rad(VIEW_FOV / 2))
	local focus = Vector3.yAxis * height / 2
	local camera = Instance.new("Camera")
	camera.FieldOfView = VIEW_FOV
	camera.CFrame = CFrame.lookAt(focus + Vector3.new(0, distance * VIEW_RISE, -distance), focus)
	camera.Parent = view
	view.CurrentCamera = camera
end

local function finishOf(recipe): string
	local steps = {}
	for _, extra in recipe.extras do
		table.insert(steps, string.lower(Config.Extras[extra].name))
	end
	local with = if #steps > 0 then `With {table.concat(steps, ", ")}` else ""
	if not recipe.shaken then
		return with
	end
	return if with ~= "" then `Shaken. {with}` else "Shaken"
end

local function drawParts()
	for index, part in chosen.parts do
		local row = parts[index]
		if not row then
			row = partTemplate:Clone()
			row.LayoutOrder = index
			row.Parent = detail.Info.Parts
			parts[index] = row
		end
		local ingredient = Config.Ingredients[part[1]]
		row.Visible = true
		row.Swatch.BackgroundColor3 = ingredient.color
		row.Label.Text = ingredient.short
		row.Amount.Text = `{RecipeCard.ounces(part[2])} oz`
	end
	for index = #chosen.parts + 1, #parts do
		parts[index].Visible = false
	end
end

local function draw()
	local staff = gui:GetAttribute("Staff") == true
	local active = player:GetAttribute(if staff then "Recipe" else "Order")
	header.Title.Text = if staff then "Pick a drink to make" else "Order a drink"
	for recipe, button in buttons do
		button.BackgroundColor3 = if recipe == chosen then CHOSEN else IDLE
		button.Tag.Visible = recipe.name == active
		button.Tag.Text = if staff then "Making" else "Ordered"
	end
	local isActive = chosen.name == active
	sendButton.Text = if staff
		then if isActive then "Stop making" else "Make this"
		elseif isActive then "Cancel order"
		else "Order"
	sendButton.BackgroundColor3 = if isActive then IDLE else SEND
	sendButton.TextColor3 = if isActive then SEND else SEND_TEXT
end

local function choose(recipe)
	chosen = recipe
	detail.Info.Title.Text = recipe.name
	detail.Info.Glass.Text = Config.Glasses[recipe.glass].name
	detail.Info.Finish.Text = finishOf(recipe)
	detail.Info.Finish.Visible = detail.Info.Finish.Text ~= ""
	local effect = Drinking.Effects[recipe.effect]
	detail.Info.Effect.Visible = Drinking.EffectsEnabled
	detail.Info.Effect.Text = if recipe.name == DrinkEffects.special()
		then `Tonight's special. {effect.name}`
		else effect.name
	detail.Info.Effect.TextColor3 = effect.color
	showDrink(detail.View, recipe)
	drawParts()
	draw()
end

local function close()
	gui:SetAttribute("Open", false)
end

local function showOpen()
	local open = gui:GetAttribute("Open") == true
	panel.Visible = open
	local selected = GuiService.SelectedObject
	if open then
		local active = DrinkEffects.recipe(player:GetAttribute(if gui:GetAttribute("Staff") then "Recipe" else "Order"))
		choose(active or chosen)
		local offset = buttons[chosen].AbsolutePosition.Y - cards.AbsolutePosition.Y
		cards.CanvasPosition += Vector2.new(0, offset / scale.Scale)
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = buttons[chosen]
		end
	elseif selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

for index, recipe in Config.Recipes do
	local button = cardTemplate:Clone()
	button.Name = recipe.name
	button.LayoutOrder = index
	button.Title.Text = recipe.name
	button.Activated:Connect(function()
		choose(recipe)
	end)
	button.Parent = cards
	buttons[recipe] = button
	task.spawn(showDrink, button.View, recipe)
end

header:WaitForChild("Close").Activated:Connect(close)
sendButton.Activated:Connect(function()
	actionRemote:FireServer(if gui:GetAttribute("Staff") then "Recipe" else "Order", chosen.name)
	close()
end)
gui:GetAttributeChangedSignal("Open"):Connect(showOpen)
gui:GetAttributeChangedSignal("Staff"):Connect(draw)
player:GetAttributeChangedSignal("Recipe"):Connect(draw)
player:GetAttributeChangedSignal("Order"):Connect(draw)

local function fitScreen()
	scale.Scale = math.min(1, Headset.room(gui).Y / FULL_SIZE_HEIGHT)
end

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()
showOpen()

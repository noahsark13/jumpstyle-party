local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending"))
local Money = require(ReplicatedStorage:WaitForChild("Cash"):WaitForChild("Money"))
local Service = require(ReplicatedStorage.Config:WaitForChild("BottleService"))

local IDLE = Color3.fromRGB(38, 38, 44)
local CHOSEN = Color3.fromRGB(88, 70, 190)
local AFFORD = Color3.fromRGB(132, 230, 166)
local TOO_MUCH = Color3.fromRGB(150, 150, 164)
local BOTTOM_GAP = 18
local PILL_GAP = 8
local FULL_SIZE_HEIGHT = 440
local VIEW_FOV = 20
local VIEW_FILL = 1.15
local BOTTLE_SPREAD = 0.62

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("BottleMenu")
local pill = gui:WaitForChild("Pill")
local panel = gui:WaitForChild("Panel")
local scale = panel:WaitForChild("UIScale")
local cards = panel:WaitForChild("Cards")
local footer = panel:WaitForChild("Footer")
local closeButton = panel:WaitForChild("Header"):WaitForChild("Close")
local template = gui:WaitForChild("Templates"):WaitForChild("Card")
local gamesGui = playerGui:WaitForChild("TableGamesGui")
local gamesPill = gamesGui:WaitForChild("Pill")
local gamesHand = gamesGui:WaitForChild("Hand")
local barHud = playerGui:WaitForChild("BarHud")
local drinkMenu = playerGui:WaitForChild("DrinkMenu")
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Bar_Action")
local stations = Workspace:WaitForChild("Club"):WaitForChild("Bar"):WaitForChild("Stations")
local tableBottles = ReplicatedStorage:WaitForChild("Barware"):WaitForChild("TableBottles")

local stepper = footer:WaitForChild("Glasses")
local sendButton = footer:WaitForChild("Send")
local countLabel = stepper:WaitForChild("Count")

local buttons = {}
local chosen = Service.Menu[1]
local open = false
local glassCount = Service.GlassPick.start

local function nameOf(item): string
	return item.name or Config.Ingredients[item.id].short
end

local function showBottles(view: ViewportFrame, item)
	local shelf = stations:WaitForChild("Station_1"):WaitForChild("Bottles")
	local middle = (#item.bottles + 1) / 2
	local tallest = 0
	for index, ingredient in item.bottles do
		local sparkling = Service.Champagne.Bottles[ingredient]
		local source = if sparkling then tableBottles:WaitForChild(sparkling.model) else shelf:WaitForChild(ingredient)
		local model = source:Clone()
		model:PivotTo(CFrame.new((index - middle) * BOTTLE_SPREAD, 0, 0))
		model.Parent = view
		tallest = math.max(tallest, source:GetAttribute("Height"))
	end
	local camera = Instance.new("Camera")
	local distance = tallest * VIEW_FILL / 2 / math.tan(math.rad(VIEW_FOV / 2))
	local focus = Vector3.yAxis * tallest / 2
	camera.FieldOfView = VIEW_FOV
	camera.CFrame = CFrame.lookAt(focus + Vector3.new(0, tallest * 0.15, -distance), focus)
	camera.Parent = view
	view.CurrentCamera = camera
end

local function affords(item): boolean
	return (player:GetAttribute("Cash") or 0) >= item.price
end

local function draw()
	for item, button in buttons do
		button.Price.TextColor3 = if affords(item) then AFFORD else TOO_MUCH
		button.BackgroundColor3 = if item == chosen then CHOSEN else IDLE
	end
	footer.Title.Text = if chosen.name then chosen.name else Config.Ingredients[chosen.id].name
	footer.About.Text = chosen.about
	local canBuy = affords(chosen)
	sendButton.Text = `{if canBuy then "Buy for" else "Need"} {Money.format(chosen.price)}`
	sendButton.BackgroundTransparency = if canBuy then 0 else 0.6
	countLabel.Text = `{glassCount} {if glassCount == 1 then "glass" else "glasses"}`
end

stepper:WaitForChild("Minus").Activated:Connect(function()
	glassCount = math.max(Service.GlassPick.least, glassCount - 1)
	draw()
end)
stepper:WaitForChild("Plus").Activated:Connect(function()
	glassCount = math.min(Service.GlassPick.most, glassCount + 1)
	draw()
end)

local function setOpen(value: boolean)
	open = value
	panel.Visible = value
	local selected = GuiService.SelectedObject
	if value and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = buttons[chosen]
	elseif not value and selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

for index, item in Service.Menu do
	local button = template:Clone()
	button.Name = item.id
	button.LayoutOrder = index
	button.Title.Text = nameOf(item)
	button.Price.Text = Money.format(item.price)
	button.Activated:Connect(function()
		chosen = item
		draw()
	end)
	button.Parent = cards
	buttons[item] = button
	task.spawn(showBottles, button.View, item)
end
draw()
player:GetAttributeChangedSignal("Cash"):Connect(draw)

pill.Activated:Connect(function()
	setOpen(true)
end)
closeButton.Activated:Connect(function()
	setOpen(false)
end)
sendButton.Activated:Connect(function()
	if not affords(chosen) then
		return
	end
	actionRemote:FireServer("OrderBottle", { id = chosen.id, glasses = glassCount })
	setOpen(false)
end)
footer:WaitForChild("Clear").Activated:Connect(function()
	actionRemote:FireServer("ClearTable")
	setOpen(false)
end)

RunService.PreRender:Connect(function()
	local ready = not player:GetAttribute("PassedOut") and not gamesHand.Visible and not gamesGui.Panel.Visible
	ready = ready and not drinkMenu:GetAttribute("Open")
	if open and not ready then
		setOpen(false)
	end
	pill.Visible = ready and not open and not player:GetAttribute("GameView")
	local beside = if gamesPill.Visible then (gamesPill.AbsoluteSize.X + PILL_GAP) / 2 else 0
	pill.Position = UDim2.new(0.5, beside, 1, -(barHud:GetAttribute("StackTop") or BOTTOM_GAP))
end)

local function fitScreen()
	scale.Scale = math.min(1, gui.AbsoluteSize.Y / FULL_SIZE_HEIGHT)
end

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()

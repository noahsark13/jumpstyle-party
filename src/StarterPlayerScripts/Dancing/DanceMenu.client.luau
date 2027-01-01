local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Dances"))
local Dancer = require(script.Parent.Dancer)
local FavoriteDances = require(script.Parent.FavoriteDances)
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))

local IDLE = Color3.fromRGB(38, 38, 44)
local CHOSEN = Color3.fromRGB(88, 70, 190)
local PILL = Color3.fromRGB(13, 13, 16)
local STAR_ON = Color3.fromRGB(196, 180, 255)
local STAR_OFF = Color3.fromRGB(245, 245, 247)
local STAR_OFF_FADE = 0.72
local LIST_HEIGHT = 394
local ROOM_AROUND_LIST = 236

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("DanceMenu")
local openButton = gui:WaitForChild("Open")
local panel = gui:WaitForChild("Panel")
local slots = panel:WaitForChild("Slots")
local emptyLabel = slots:WaitForChild("Empty")
local searchBox = panel:WaitForChild("Search"):WaitForChild("Box")
local stopButton = panel:WaitForChild("Stop")
local closeButton = panel:WaitForChild("Header"):WaitForChild("Close")
local template = gui:WaitForChild("Templates"):WaitForChild("Row")
local toggle = gui:WaitForChild("DanceControls"):WaitForChild("Toggle")

local buttons: { GuiButton } = {}

local function firstShown(): GuiButton?
	local first: GuiButton? = nil
	for _, button in buttons do
		if button.Visible and (not first or button.LayoutOrder < first.LayoutOrder) then
			first = button
		end
	end
	return first
end

local function setOpen(open: boolean)
	if not open then
		searchBox:ReleaseFocus()
		searchBox.Text = ""
		slots.CanvasPosition = Vector2.zero
	end
	gui:SetAttribute("Open", open)
	panel.Visible = open
	local selected = GuiService.SelectedObject
	if open and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = firstShown()
	elseif not open and selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

local function draw()
	local current = Dancer.current()
	for index, button in buttons do
		button.BackgroundColor3 = if index == current then CHOSEN else IDLE
	end
	openButton.BackgroundColor3 = if current then CHOSEN else PILL
	stopButton.Visible = current ~= nil
end

for index, slot in Config.Slots do
	local button = template:Clone()
	button.Name = slot.Name
	button.Title.Text = slot.Name
	button.Activated:Connect(function()
		if Dancer.current() == index then
			Dancer.stop()
		else
			Dancer.play(index)
		end
	end)
	button.Star.Activated:Connect(function()
		FavoriteDances.toggle(slot.Id)
	end)
	button.Parent = slots
	table.insert(buttons, button)
end

local function drawFavorites()
	local favorites = FavoriteDances.read()
	for index, button in buttons do
		local starred = favorites[Config.Slots[index].Id] == true
		button.LayoutOrder = if starred then index else index + #buttons
		button.Star.TextColor3 = if starred then STAR_ON else STAR_OFF
		button.Star.TextTransparency = if starred then 0 else STAR_OFF_FADE
	end
end

local function search()
	local wanted = string.lower(string.match(searchBox.Text, "^%s*(.-)%s*$") :: string)
	for index, button in buttons do
		button.Visible = string.find(string.lower(Config.Slots[index].Name), wanted, 1, true) ~= nil
	end
	emptyLabel.Visible = firstShown() == nil
	slots.CanvasPosition = Vector2.zero
end

FavoriteDances.observe(drawFavorites)
searchBox:GetPropertyChangedSignal("Text"):Connect(search)
Dancer.Changed:Connect(draw)
stopButton.Activated:Connect(Dancer.stop)

local function close()
	setOpen(false)
end

closeButton.Activated:Connect(close)
MenuKit.closeForOthers(gui, close)
toggle.Pressed:Connect(function()
	if
		not UserInputService:GetFocusedTextBox()
		and not player:GetAttribute("GameView")
		and not player:GetAttribute("CameraUp")
	then
		setOpen(not panel.Visible)
	end
end)
player:GetAttributeChangedSignal("GameView"):Connect(function()
	if player:GetAttribute("GameView") then
		setOpen(false)
	end
end)

local function fitScreen()
	slots.Size = UDim2.new(1, 0, 0, math.min(LIST_HEIGHT, Headset.room(gui).Y - ROOM_AROUND_LIST))
end

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()
setOpen(false)
draw()

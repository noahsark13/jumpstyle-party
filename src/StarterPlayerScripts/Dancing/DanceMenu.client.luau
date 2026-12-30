local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Dances"))
local Dancer = require(script.Parent.Dancer)
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))

local IDLE = Color3.fromRGB(38, 38, 44)
local CHOSEN = Color3.fromRGB(88, 70, 190)
local PILL = Color3.fromRGB(13, 13, 16)
local EMPTY_TEXT = 0.6
local LIST_HEIGHT = 330
local ROOM_AROUND_LIST = 190

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("DanceMenu")
local openButton = gui:WaitForChild("Open")
local panel = gui:WaitForChild("Panel")
local slots = panel:WaitForChild("Slots")
local stopButton = panel:WaitForChild("Stop")
local closeButton = panel:WaitForChild("Header"):WaitForChild("Close")
local template = gui:WaitForChild("Templates"):WaitForChild("Slot")
local toggle = gui:WaitForChild("DanceControls"):WaitForChild("Toggle")

local buttons: { GuiButton } = {}

local function setOpen(open: boolean)
	gui:SetAttribute("Open", open)
	panel.Visible = open
	local selected = GuiService.SelectedObject
	if open and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = buttons[1]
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
	local ready = slot.Id ~= 0
	local button = template:Clone()
	button.Name = slot.Name
	button.LayoutOrder = index
	button.Title.Text = slot.Name
	button.Title.TextTransparency = if ready then 0 else EMPTY_TEXT
	button.Hint.Text = if ready then "" else Config.EmptyText
	button.Interactable = ready
	button.Activated:Connect(function()
		if Dancer.current() == index then
			Dancer.stop()
		else
			Dancer.play(index)
		end
	end)
	button.Parent = slots
	table.insert(buttons, button)
end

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

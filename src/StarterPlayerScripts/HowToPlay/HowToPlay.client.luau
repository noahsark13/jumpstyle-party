local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("HowToPlay"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("HowToPlayGui")
local card = gui:WaitForChild("Card")
local header = card:WaitForChild("Header")
local goal = card:WaitForChild("Goal")
local list = card:WaitForChild("List")
local layout = list:WaitForChild("UIListLayout")
local rowTemplate = gui:WaitForChild("Templates"):WaitForChild("Row")
local controls = gui:WaitForChild("HowToPlayControls")
local pitGui = playerGui:WaitForChild("PitGamesGui")
local tableGui = playerGui:WaitForChild("TableGamesGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local pitGame: string? = nil
local tableGame: string? = nil
local shown: string? = nil
local outside: InputObject? = nil

local function current(): string?
	return pitGame or tableGame
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function fit()
	local around = card.AbsoluteSize.Y - list.AbsoluteSize.Y
	local room = Headset.room(gui).Y - Config.Margin * 2 - around
	list.Size = UDim2.new(1, 0, 0, math.max(math.min(layout.AbsoluteContentSize.Y, room), 0))
end

local function fill(key: string)
	local info = Config.Games[key]
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	header.Title.Text = info.Title
	goal.Text = info.Goal
	for index, entry in info.Rows do
		local row = rowTemplate:Clone()
		row.LayoutOrder = index
		row.Head.Text = entry.Head
		row.Words.Text = if touch and entry.Touch then entry.Touch else entry.Text
		row.Visible = true
		row.Parent = list
	end
	list.CanvasPosition = Vector2.zero
end

local function show(key: string?)
	if key == shown then
		return
	end
	shown = key
	outside = nil
	player:SetAttribute(Config.ReadingAttribute, if key then true else nil)
	if key then
		fill(key)
	end
	card.Visible = key ~= nil
	local selected = GuiService.SelectedObject
	if key and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = header.Close
	elseif not key and selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

local function toggle()
	show(if shown then nil else current())
end

local function changed()
	controls.Enabled = current() ~= nil
	if shown and shown ~= current() then
		show(nil)
	end
end

remotes:WaitForChild("PG_State").OnClientEvent:Connect(function(view)
	pitGame = view and view.game
	changed()
end)

remotes:WaitForChild("TG_State").OnClientEvent:Connect(function(view)
	tableGame = view and view.game
	changed()
end)

for _, button in
	{
		pitGui:WaitForChild("Board"):WaitForChild("Strip"):WaitForChild("HowTo"),
		tableGui:WaitForChild("Panel"):WaitForChild("Header"):WaitForChild("HowTo"),
		tableGui:WaitForChild("HowTo"),
		header:WaitForChild("Close"),
	}
do
	button.Activated:Connect(toggle)
end

controls:WaitForChild("Toggle").Pressed:Connect(function()
	if not UserInputService:GetFocusedTextBox() and not Players.LocalPlayer:GetAttribute("CameraUp") then
		toggle()
	end
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if shown and not processed and isPress(input) then
		outside = input
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input == outside then
		show(nil)
	end
end)

layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
card:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
changed()

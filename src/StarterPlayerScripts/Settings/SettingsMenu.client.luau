local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Settings"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))

local ON = Color3.fromRGB(88, 70, 190)
local OFF = Color3.fromRGB(52, 52, 60)
local KNOB_ON = UDim2.new(1, -3, 0.5, 0)
local KNOB_OFF = UDim2.new(0, 21, 0.5, 0)
local SWITCH_TWEEN = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SCREEN_MARGIN = 24

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("SettingsMenu")
local panel = gui:WaitForChild("Panel")
local scale = panel:WaitForChild("UIScale")
local rows = panel:WaitForChild("Rows")
local templates = gui:WaitForChild("Templates")
local toggle = gui:WaitForChild("SettingsControls"):WaitForChild("Toggle")
local closeButton = panel:WaitForChild("Header"):WaitForChild("Close")
local changeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Settings_Change")

local sendAt: { [string]: number } = {}
local firstButton: GuiButton? = nil

local function send(key: string)
	local waiting = sendAt[key] ~= nil
	sendAt[key] = os.clock() + Config.SendDelaySeconds
	if waiting then
		return
	end
	task.spawn(function()
		while os.clock() < sendAt[key] do
			task.wait(sendAt[key] - os.clock())
		end
		sendAt[key] = nil
		changeRemote:FireServer(key, PlayerSettings.get(key))
	end)
end

local function change(key: string, value: any)
	if PlayerSettings.get(key) == value then
		return
	end
	PlayerSettings.set(key, value)
	send(key)
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function bindSlider(row, key: string)
	local track = row:WaitForChild("Track")
	local dragging: InputObject? = nil

	local function follow(input: InputObject)
		local along = (input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X
		change(key, math.round(math.clamp(along, 0, 1) * 100) / 100)
	end

	local function step(direction: number)
		local steps = math.round(PlayerSettings.get(key) / Config.SliderStep) + direction
		change(key, math.clamp(steps * Config.SliderStep, 0, 1))
	end

	track.InputBegan:Connect(function(input)
		if isPress(input) then
			dragging = input
			follow(input)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		local mouse = dragging.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement
		if mouse or input == dragging then
			follow(input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == dragging or (dragging and isPress(input) and input.UserInputType == dragging.UserInputType) then
			dragging = nil
		end
	end)
	row.Less.Activated:Connect(function()
		step(-1)
	end)
	row.More.Activated:Connect(function()
		step(1)
	end)

	PlayerSettings.observe(key, function()
		local value = PlayerSettings.get(key)
		track.Bar.Fill.Size = UDim2.fromScale(value, 1)
		track.Bar.Handle.Position = UDim2.fromScale(value, 0.5)
		row.Value.Text = if value <= 0 then "Off" else `{math.round(value * 100)}%`
	end)
	return row.Less
end

local function bindSwitch(row, key: string, inverted: boolean)
	row.Activated:Connect(function()
		change(key, not PlayerSettings.get(key))
	end)
	PlayerSettings.observe(key, function()
		local on = PlayerSettings.get(key) ~= inverted
		TweenService:Create(row.Switch, SWITCH_TWEEN, { BackgroundColor3 = if on then ON else OFF }):Play()
		TweenService:Create(row.Switch.Knob, SWITCH_TWEEN, { Position = if on then KNOB_ON else KNOB_OFF }):Play()
	end)
	return row
end

for index, item in Config.Items do
	if item.kind == "flag" then
		continue
	end
	local row = templates:WaitForChild(if item.kind == "slider" then "Slider" else "Switch"):Clone()
	row.Name = item.key
	row.LayoutOrder = index
	row.Title.Text = item.name
	row.Parent = rows
	local button = if item.kind == "slider"
		then bindSlider(row, item.key)
		else bindSwitch(row, item.key, item.inverted == true)
	firstButton = firstButton or button
	if item.vr ~= nil then
		row.Visible = item.vr == Headset.on()
		Headset.whenOn(function()
			row.Visible = item.vr
		end)
	end
end

local function setOpen(open: boolean)
	gui:SetAttribute("Open", open)
	panel.Visible = open
	local selected = GuiService.SelectedObject
	if open and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = firstButton
	elseif not open and selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

local function fitScreen()
	local needed = panel.AbsoluteSize / scale.Scale + Vector2.one * SCREEN_MARGIN
	local fit = Headset.room(gui) / needed
	scale.Scale = math.min(1, fit.X, fit.Y)
end

toggle.Pressed:Connect(function()
	if not UserInputService:GetFocusedTextBox() and not Players.LocalPlayer:GetAttribute("CameraUp") then
		setOpen(not panel.Visible)
		fitScreen()
	end
end)

local function close()
	setOpen(false)
end

closeButton.Activated:Connect(close)
MenuKit.closeForOthers(gui, close)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
setOpen(false)

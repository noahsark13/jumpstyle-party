local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).Camera
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))

local STEP = "DJCamera"
local OWN_VIEW = 1
local BUSY_ATTRIBUTES = { "CameraUp", "GameView", "PassedOut" }

local player = Players.LocalPlayer
local djGui = player:WaitForChild("PlayerGui"):WaitForChild("DJGui")
local picker = djGui:WaitForChild("Camera")
local label = picker:WaitForChild("Label")
local booth = Workspace:WaitForChild("DJBooth"):WaitForChild("BoothPart") :: BasePart
local boothFrame = booth.CFrame

local index = OWN_VIEW
local shownFor = 0
local ownFieldOfView = Workspace.CurrentCamera.FieldOfView
local ownFacing = CFrame.identity

local function isBusy(): boolean
	for _, name in BUSY_ATTRIBUTES do
		if player:GetAttribute(name) then
			return true
		end
	end
	return false
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	local view = Config.Views[index]
	shownFor += dt
	local sway = 0
	if not PlayerSettings.isStill() then
		sway = math.sin(shownFor / Config.SwaySeconds * 2 * math.pi) * view.sway
	end
	local look = boothFrame:PointToWorldSpace(view.look)
	local frame = CFrame.lookAt(boothFrame:PointToWorldSpace(view.at), look)
	local eye = frame.Position + frame.RightVector * sway
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = view.fieldOfView
	camera.CFrame = CFrame.lookAt(eye, look)
	camera.Focus = CFrame.new(look)
end

local function giveBack()
	RunService:UnbindFromRenderStep(STEP)
	local camera = Workspace.CurrentCamera
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
	camera.FieldOfView = ownFieldOfView
	camera.CFrame = ownFacing + camera.CFrame.Position
	camera.CameraType = Enum.CameraType.Custom
end

local function show(wanted: number)
	local previous = index
	index = wanted
	label.Text = Config.Views[index].name
	if index == previous then
		return
	elseif index == OWN_VIEW then
		giveBack()
		return
	end
	shownFor = 0
	if previous == OWN_VIEW then
		ownFieldOfView = Workspace.CurrentCamera.FieldOfView
		ownFacing = Workspace.CurrentCamera.CFrame.Rotation
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value, step)
	end
end

local function flip(by: number)
	if djGui.Enabled and not isBusy() then
		show((index - 1 + by) % #Config.Views + 1)
	end
end

local function refresh()
	if not djGui.Enabled or isBusy() then
		show(OWN_VIEW)
	end
	picker.Visible = not Headset.on() and not isBusy() and not player:GetAttribute("BoothView")
end

picker:WaitForChild("Back").Activated:Connect(function()
	flip(-1)
end)
picker:WaitForChild("Next").Activated:Connect(function()
	flip(1)
end)
label.Activated:Connect(function()
	show(OWN_VIEW)
end)
djGui:GetPropertyChangedSignal("Enabled"):Connect(refresh)
player:GetAttributeChangedSignal("BoothView"):Connect(refresh)
for _, name in BUSY_ATTRIBUTES do
	player:GetAttributeChangedSignal(name):Connect(refresh)
end
Headset.whenOn(refresh)
label.Text = Config.Views[OWN_VIEW].name
refresh()

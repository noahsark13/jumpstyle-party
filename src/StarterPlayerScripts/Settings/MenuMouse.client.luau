local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("MenuMouse"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local free = playerGui:WaitForChild("MenuMouse"):WaitForChild("Free") :: TextButton

local leaving = false

local function menuOpen(): boolean
	for guiName, panels in Config.Panels do
		local gui = playerGui:FindFirstChild(guiName)
		if gui and gui.Enabled then
			for _, name in panels do
				local panel = gui:FindFirstChild(name)
				if panel and panel.Visible then
					return true
				end
			end
		end
	end
	return false
end

local function distanceOut(): number
	local camera = Workspace.CurrentCamera
	return (camera.CFrame.Position - camera.Focus.Position).Magnitude
end

local function canLeave(): boolean
	return not leaving
		and player.CameraMode == Enum.CameraMode.Classic
		and Workspace.CurrentCamera.CameraType == Enum.CameraType.Custom
		and distanceOut() < Config.ZoomOut.FirstPersonWithin
end

local function leaveFirstPerson()
	leaving = true
	local least = player.CameraMinZoomDistance
	local away = math.min(Config.ZoomOut.Distance, player.CameraMaxZoomDistance)
	local giveUpAt = os.clock() + Config.ZoomOut.MostSeconds
	player.CameraMinZoomDistance = math.max(away, least)
	repeat
		RunService.RenderStepped:Wait()
	until distanceOut() >= away * Config.ZoomOut.NearlyOut or os.clock() > giveUpAt
	player.CameraMinZoomDistance = least
	leaving = false
end

RunService.RenderStepped:Connect(function()
	local wanted = UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default and menuOpen()
	if free.Visible ~= wanted then
		free.Visible = wanted
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseWheel or input.Position.Z >= 0 then
		return
	end
	if canLeave() and menuOpen() then
		leaveFirstPerson()
	end
end)

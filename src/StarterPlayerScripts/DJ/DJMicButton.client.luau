--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).Mic

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local actionRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_Action") :: RemoteEvent
local audioFolder = Workspace:WaitForChild("DJAudio")

local button: TextButton? = nil
local device: AudioDeviceInput? = nil
local deviceChanged: RBXScriptConnection? = nil

local function isLive(): boolean
	return audioFolder:GetAttribute(Config.Attribute) == player.UserId
end

local function draw()
	if not button then
		return
	end
	local live = isLive()
	local muted = live and device ~= nil and device.Muted
	button.Visible = device ~= nil
	button.Text = if muted then Config.MutedText elseif live then Config.OnText else Config.OffText
	button.BackgroundColor3 = if live and not muted then Config.OnColor else Config.OffColor
	button.TextColor3 = if live and not muted then Config.OnTextColor else Config.OffTextColor
end

local function findDevice()
	local found = player:FindFirstChildWhichIsA("AudioDeviceInput")
	if found ~= device then
		if deviceChanged then
			deviceChanged:Disconnect()
			deviceChanged = nil
		end
		device = found
		if found then
			deviceChanged = found:GetPropertyChangedSignal("Muted"):Connect(draw)
		end
	end
	draw()
end

local function follow(gui: Instance)
	if gui.Name ~= "DJGui" then
		return
	end
	local found = gui:WaitForChild("Top"):WaitForChild("Mic") :: TextButton
	button = found
	found.Activated:Connect(function()
		actionRemote:FireServer({ action = "SetMic", on = not isLive() })
	end)
	draw()
end

player.ChildAdded:Connect(findDevice)
player.ChildRemoved:Connect(findDevice)
audioFolder:GetAttributeChangedSignal(Config.Attribute):Connect(draw)
playerGui.ChildAdded:Connect(follow)
findDevice()
local current = playerGui:FindFirstChild("DJGui")
if current then
	follow(current)
end

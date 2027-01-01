local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local OpenMenus = require(script.Parent:WaitForChild("OpenMenus"))

local player = Players.LocalPlayer

local function show(kind: Enum.CoreGuiType, wanted: boolean)
	if StarterGui:GetCoreGuiEnabled(kind) ~= wanted then
		StarterGui:SetCoreGuiEnabled(kind, wanted)
	end
end

RunService.RenderStepped:Connect(function()
	if player:GetAttribute("HudHidden") then
		return
	end
	local inGame = player:GetAttribute("GameView") == true
	show(Enum.CoreGuiType.Backpack, Headset.on() and not inGame and not player:GetAttribute("BoothView"))
	show(Enum.CoreGuiType.PlayerList, not inGame and not OpenMenus.isAnyOpen("Hotbar"))
end)

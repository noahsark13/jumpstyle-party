local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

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
	show(Enum.CoreGuiType.Backpack, not inGame and not player:GetAttribute("BoothView"))
	show(Enum.CoreGuiType.PlayerList, not inGame and not OpenMenus.isAnyOpen())
end)

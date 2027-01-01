local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("HudButtons"))
local MenuKit = require(script.Parent:WaitForChild("MenuKit"))

local SLIDE = TweenInfo.new(Config.TuckSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BADGED_MENUS = { "Goals", "DailyReward", "PhotoAlbum", "InventoryMenu" }

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local toggle = playerGui:WaitForChild("HudTuck"):WaitForChild("Toggle")
local arrow = toggle:WaitForChild("Arrow")
local dot = toggle:WaitForChild("Dot")
local restingPosition = toggle.Position

local badges: { GuiObject } = {}
for _, name in BADGED_MENUS do
	table.insert(badges, playerGui:WaitForChild(name):WaitForChild("Open"):WaitForChild("Badge"))
end

local function hasNews(): boolean
	for _, badge in badges do
		if badge.Visible then
			return true
		end
	end
	return false
end

toggle.Activated:Connect(function()
	local tucked = not player:GetAttribute("HudTucked")
	player:SetAttribute("HudTucked", tucked)
	local position = if tucked then toggle:GetAttribute("TuckedPosition") else restingPosition
	TweenService:Create(toggle, SLIDE, { Position = position }):Play()
	arrow.Rotation = if tucked then 180 else 0
end)

RunService.PreRender:Connect(function()
	toggle.Visible = UserInputService.PreferredInput == Enum.PreferredInput.Touch and MenuKit.isReady()
	dot.Visible = player:GetAttribute("HudTucked") == true and hasNews()
end)

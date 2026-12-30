local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local HudButtons = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("HudButtons"))

local WHITE = Color3.fromRGB(245, 245, 247)
local DARK = Color3.fromRGB(26, 24, 34)
local DIMMED = 0.72
local DEEPEN = 0.35
local MARGIN = 24
local FRONT_ORDER = 6
local TUCK = TweenInfo.new(HudButtons.TuckSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BIG_MENUS = {
	"ShopMenu",
	"InventoryMenu",
	"PhotoAlbum",
	"Music",
	"Goals",
	"Leaders",
	"DailyReward",
	"GroupReward",
	"SettingsMenu",
	"ProfileMenu",
	"DanceMenu",
}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gamesGui = playerGui:WaitForChild("TableGamesGui")
local gamesHand = gamesGui:WaitForChild("Hand")
local gamesPanel = gamesGui:WaitForChild("Panel")
local drinkMenu = playerGui:WaitForChild("DrinkMenu")

local MenuKit = {}

function MenuKit.isReady(): boolean
	return not player:GetAttribute("PassedOut")
		and not player:GetAttribute("GameView")
		and not player:GetAttribute("CameraUp")
		and not player:GetAttribute("BoothView")
		and not gamesHand.Visible
		and not gamesPanel.Visible
		and not drinkMenu:GetAttribute("Open")
end

function MenuKit.isAnyOpen(): boolean
	for _, name in BIG_MENUS do
		if playerGui:WaitForChild(name):GetAttribute("Open") then
			return true
		end
	end
	return false
end

function MenuKit.setButton(button: TextButton, text: string, ready: boolean)
	button.Label.Text = text
	button.Label.TextTransparency = if ready then 0 else 0.35
	button.Fill.BackgroundTransparency = if ready then 0 else DIMMED
	button.Label.TextColor3 = if ready then button:GetAttribute("Ink") else WHITE
end

function MenuKit.tinted(accent: { Color3 }, share: number): ColorSequence
	local first, last = accent[1], accent[#accent]
	return ColorSequence.new(first:Lerp(DARK, share), last:Lerp(DARK, math.min(1, share + DEEPEN)))
end

function MenuKit.fitScreen(gui: ScreenGui, panel: Frame)
	local function fit()
		local room = Headset.room(gui) - Vector2.one * MARGIN
		panel.UIScale.Scale = math.min(1, room.X / panel.Size.X.Offset, room.Y / panel.Size.Y.Offset)
	end
	local restingOrder = gui.DisplayOrder
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		gui.DisplayOrder = if panel.Visible then FRONT_ORDER else restingOrder
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
end

function MenuKit.closeForOthers(gui: ScreenGui, close: () -> ())
	for _, name in BIG_MENUS do
		if name ~= gui.Name then
			local other = playerGui:WaitForChild(name)
			other:GetAttributeChangedSignal("Open"):Connect(function()
				if other:GetAttribute("Open") and gui:GetAttribute("Open") then
					close()
				end
			end)
		end
	end
end

function MenuKit.clearRows(list: Instance, name: string)
	for _, child in list:GetChildren() do
		if child.Name == name then
			child:Destroy()
		end
	end
end

function MenuKit.dock(button: GuiButton)
	local corner = button.Position
	local function wanted(): UDim2
		if UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
			return corner
		end
		local tuck = if player:GetAttribute("HudTucked") then HudButtons.TuckDistance else 0
		return button:GetAttribute("TouchPosition") - UDim2.fromOffset(tuck, 0)
	end
	local function slide()
		TweenService:Create(button, TUCK, { Position = wanted() }):Play()
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(slide)
	player:GetAttributeChangedSignal("HudTucked"):Connect(slide)
	button.Position = wanted()
end

return MenuKit

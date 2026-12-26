local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))

local WHITE = Color3.fromRGB(245, 245, 247)
local DARK = Color3.fromRGB(26, 24, 34)
local DIMMED = 0.72
local DEEPEN = 0.35
local MARGIN = 24
local FRONT_ORDER = 6
local BIG_MENUS = { "ShopMenu", "InventoryMenu", "Music" }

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
		and not gamesHand.Visible
		and not gamesPanel.Visible
		and not drinkMenu:GetAttribute("Open")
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
	local function place()
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		button.Position = if touch then button:GetAttribute("TouchPosition") else corner
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(place)
	place()
end

return MenuKit

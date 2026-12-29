local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))

local MARGIN = 24
local STEPS = 2

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("PhotoGui")
local help = gui:WaitForChild("SaveHelp")
local panel = help:WaitForChild("Panel")
local steps = panel:WaitForChild("Steps")
local retryButton = panel:WaitForChild("Retry")

local PhotoSaveHelp = {}

local onRetry: (() -> ())? = nil

local function fit()
	local room = Headset.room(gui) - Vector2.one * MARGIN
	panel.UIScale.Scale = math.min(1, room.X / panel.Size.X.Offset, room.Y / panel.Size.Y.Offset)
end

function PhotoSaveHelp.close()
	onRetry = nil
	help.Visible = false
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(help) then
		GuiService.SelectedObject = nil
	end
end

function PhotoSaveHelp.show(stoppedAt: number, retry: () -> ())
	for index = 1, STEPS do
		local step = steps:WaitForChild(`Step{index}`)
		step.Ring.Enabled = index == stoppedAt
	end
	onRetry = retry
	fit()
	help.Visible = true
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = retryButton
	end
end

retryButton.Activated:Connect(function()
	local retry = onRetry
	PhotoSaveHelp.close()
	if retry then
		retry()
	end
end)
panel:WaitForChild("Close").Activated:Connect(PhotoSaveHelp.close)
for _, name in { "GameView", "CameraUp", "PassedOut" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		if player:GetAttribute(name) then
			PhotoSaveHelp.close()
		end
	end)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
help.Visible = false

return PhotoSaveHelp

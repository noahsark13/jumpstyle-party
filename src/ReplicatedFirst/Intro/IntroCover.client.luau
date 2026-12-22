local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")

local RESCUE_SECONDS = 45
local LOGO_WAIT_SECONDS = 4

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = ReplicatedFirst:WaitForChild("IntroGui"):Clone()

player:SetAttribute("MusicMuffle", 1)
gui.Parent = playerGui
ReplicatedFirst:RemoveDefaultLoadingScreen()

local title = gui:WaitForChild("Title")
local empty = title:WaitForChild("Empty")
local fill = title:WaitForChild("Fill")
local white = fill:WaitForChild("Logo")
local level = 0
local logoReady = false
local filling: RBXScriptConnection
filling = RunService.PreRender:Connect(function(deltaTime: number)
	local progress = gui:GetAttribute("Progress")
	if not logoReady or level >= progress then
		return
	end
	level = math.min(level + deltaTime / gui:GetAttribute("FillSeconds"), progress)
	fill.Size = UDim2.fromScale(1, level)
	white.Size = UDim2.fromScale(1, 1 / level)
	if level >= 1 then
		filling:Disconnect()
		gui:SetAttribute("Filled", true)
	end
end)

local function useBackup()
	for _, holder in { empty, white } do
		holder:WaitForChild("Image").Visible = false
		holder:WaitForChild("Backup").Visible = true
	end
end

task.spawn(function()
	local image = empty:WaitForChild("Image")
	task.spawn(function()
		ContentProvider:PreloadAsync({ image })
	end)
	local deadline = os.clock() + LOGO_WAIT_SECONDS
	while not image.IsLoaded and os.clock() < deadline do
		task.wait()
	end
	if not image.IsLoaded then
		useBackup()
	end
	logoReady = true
end)

task.wait(RESCUE_SECONDS)
if gui.Parent and not player:GetAttribute("IntroStarted") then
	warn("[Intro] The intro never started, showing the club")
	player:SetAttribute("MusicMuffle", 0)
	gui:Destroy()
end

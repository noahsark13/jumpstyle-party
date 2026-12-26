local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")

local RESCUE_SECONDS = 45
local LOGO_WAIT_SECONDS = 5
local LONGEST_FRAME = 0.1
local LOGO_TRIES = 4
local LOGO_RETRY_SECONDS = 0.5
local FLASHING_KEY = "FlashingLights"
local FLASHING_ATTRIBUTE = "SettingFlashingLights"
local LOADED_ATTRIBUTE = "SettingsLoaded"

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = ReplicatedFirst:WaitForChild("IntroGui"):Clone()

player:SetAttribute("MusicMuffle", 1)
local function passInVr()
	if VRService.VREnabled then
		gui.Enabled = false
		gui:SetAttribute("Warned", true)
		gui:SetAttribute("Filled", true)
	end
end

VRService:GetPropertyChangedSignal("VREnabled"):Connect(passInVr)
passInVr()
gui.Parent = playerGui
if not VRService.VREnabled then
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end

local title = gui:WaitForChild("Title")
local empty = title:WaitForChild("Empty")
local fill = title:WaitForChild("Fill")
local white = fill:WaitForChild("Logo")
local level = 0
local logoReady = false
local logoFetched = false
local filling: RBXScriptConnection
filling = RunService.PreRender:Connect(function(deltaTime: number)
	local progress = gui:GetAttribute("Progress")
	if not logoReady or not gui:GetAttribute("Warned") or level >= progress then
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

local function showLogo(shown: boolean)
	for _, holder in { empty, white } do
		holder:WaitForChild("Image").Visible = shown
		holder:WaitForChild("Backup").Visible = not shown
	end
end

local function fetchLogo(image: ImageLabel)
	for _ = 1, LOGO_TRIES do
		local status: Enum.AssetFetchStatus? = nil
		ContentProvider:PreloadAsync({ image }, function(_, fetched)
			status = fetched
		end)
		if status == Enum.AssetFetchStatus.Success then
			logoFetched = true
			return
		end
		warn(`[Intro] The logo didn't load: {status}`)
		task.wait(LOGO_RETRY_SECONDS)
	end
end

task.spawn(function()
	local started = os.clock()
	local image = empty:WaitForChild("Image")
	task.spawn(fetchLogo, image)
	local waited = 0
	while gui.Parent and not (logoFetched or image.IsLoaded) do
		waited += math.min(RunService.PreRender:Wait(), LONGEST_FRAME)
		if waited >= LOGO_WAIT_SECONDS and not logoReady then
			showLogo(false)
			logoReady = true
		end
	end
	if not gui.Parent then
		return
	end
	showLogo(true)
	logoReady = true
	print(string.format("[Intro] Logo ready after %.1f s", os.clock() - started))
end)

local function turnFlashingOff()
	local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))
	local changeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Settings_Change")
	PlayerSettings.set(FLASHING_KEY, false)
	while not player:GetAttribute(LOADED_ATTRIBUTE) do
		player:GetAttributeChangedSignal(LOADED_ATTRIBUTE):Wait()
	end
	PlayerSettings.set(FLASHING_KEY, false)
	changeRemote:FireServer(FLASHING_KEY, false)
end

local function showWarning()
	local warning = gui:WaitForChild("Warning")
	local controls = gui:WaitForChild("WarningControls")
	local buttons = warning:WaitForChild("Body"):WaitForChild("Buttons")
	local input = UserInputService.PreferredInput
	for name, keys in { TurnOff = { "F", "X" }, Continue = { "Space", "A" } } do
		local label = buttons:WaitForChild(name):WaitForChild("Label")
		if input == Enum.PreferredInput.Gamepad then
			label.Text ..= `  [{keys[2]}]`
		elseif input == Enum.PreferredInput.KeyboardAndMouse then
			label.Text ..= `  [{keys[1]}]`
		end
	end
	local done = false
	controls:WaitForChild("Continue").Pressed:Once(function()
		done = true
	end)
	controls:WaitForChild("TurnOff").Pressed:Once(function()
		done = true
		turnFlashingOff()
	end)
	local shown = 0
	while not done and shown < warning:GetAttribute("MostSeconds") do
		shown += math.min(RunService.PreRender:Wait(), LONGEST_FRAME)
		controls.Enabled = shown >= warning:GetAttribute("ReadSeconds")
		if player:GetAttribute(FLASHING_ATTRIBUTE) == false or VRService.VREnabled then
			done = true
		end
	end
	controls.Enabled = false
	local fade = TweenService:Create(
		warning,
		TweenInfo.new(warning:GetAttribute("FadeSeconds"), Enum.EasingStyle.Sine),
		{ GroupTransparency = 1 }
	)
	fade:Play()
	fade.Completed:Wait()
	warning.Visible = false
	gui:SetAttribute("Warned", true)
end

if not VRService.VREnabled then
	task.spawn(showWarning)
end

task.wait(RESCUE_SECONDS)
if gui.Parent and not player:GetAttribute("IntroStarted") then
	warn("[Intro] The intro never started, showing the club")
	player:SetAttribute("MusicMuffle", 0)
	gui:Destroy()
end

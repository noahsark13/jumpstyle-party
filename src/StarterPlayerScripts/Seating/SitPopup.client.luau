local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Seating")).Prompt

local PRESSED_SCALE = 0.86
local START_SCALE = 0.6
local TOUCH_TEXT = "Tap"

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local template = ReplicatedStorage:WaitForChild("Seating"):WaitForChild("SitPopup") :: BillboardGui
local seats = Workspace:WaitForChild("Club"):WaitForChild("Seats")

local popIn = TweenInfo.new(Config.PopSeconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local push = TweenInfo.new(Config.PressSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local cleanups: { [ProximityPrompt]: () -> () } = {}

local function drawKey(popup: BillboardGui, prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
	local key = popup.Button.Key
	local gamepad = inputType == Enum.ProximityPromptInputType.Gamepad
	key.Letter.Visible = not gamepad
	key.Icon.Visible = gamepad
	if gamepad then
		key.Icon.Image = UserInputService:GetImageForKeyCode(prompt.GamepadKeyCode)
	elseif inputType == Enum.ProximityPromptInputType.Touch then
		key.Letter.Text = TOUCH_TEXT
	else
		key.Letter.Text = UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
	end
	key.Letter.TextSize = if inputType == Enum.ProximityPromptInputType.Touch then 17 else 32
end

local function show(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
	local popup = template:Clone()
	local scale = popup.Button.UIScale
	local connections: { RBXScriptConnection } = {}
	drawKey(popup, prompt, inputType)
	popup.Button.Action.Text = prompt.ActionText
	popup.Adornee = prompt.Parent
	scale.Scale = START_SCALE
	popup.Enabled = true
	popup.Parent = playerGui
	TweenService:Create(scale, popIn, { Scale = 1 }):Play()

	table.insert(
		connections,
		prompt:GetPropertyChangedSignal("ActionText"):Connect(function()
			popup.Button.Action.Text = prompt.ActionText
		end)
	)

	local function press(down: boolean)
		TweenService:Create(scale, push, { Scale = if down then PRESSED_SCALE else 1 }):Play()
	end
	table.insert(
		connections,
		prompt.PromptButtonHoldBegan:Connect(function()
			press(true)
		end)
	)
	table.insert(
		connections,
		prompt.PromptButtonHoldEnded:Connect(function()
			press(false)
		end)
	)
	table.insert(
		connections,
		popup.Button.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				prompt:InputHoldBegin()
			end
		end)
	)
	table.insert(
		connections,
		popup.Button.InputEnded:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				prompt:InputHoldEnd()
			end
		end)
	)

	cleanups[prompt] = function()
		cleanups[prompt] = nil
		for _, connection in connections do
			connection:Disconnect()
		end
		popup:Destroy()
	end
end

ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
	if prompt.Name ~= Config.Name and not table.find(Config.OtherNames, prompt.Name) then
		return
	end
	if cleanups[prompt] then
		cleanups[prompt]()
	end
	show(prompt, inputType)
end)
ProximityPromptService.PromptHidden:Connect(function(prompt)
	if cleanups[prompt] then
		cleanups[prompt]()
	end
end)

local function reach(prompt: Instance, seated: boolean)
	if prompt.Name == Config.Name and prompt:IsA("ProximityPrompt") then
		prompt.MaxActivationDistance = if seated then 0 else Config.Distance
	end
end

local function watch(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local function update()
		local isLimp = player:GetAttribute("Down") and not player:GetAttribute("Crawling")
		local seated = humanoid.SeatPart ~= nil or isLimp or player:GetAttribute("Carrying")
		for _, seat in seats:GetChildren() do
			local prompt = seat:FindFirstChild(Config.Name)
			if prompt then
				reach(prompt, seated)
			end
		end
	end
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(update)
	local signals = {
		player:GetAttributeChangedSignal("Down"):Connect(update),
		player:GetAttributeChangedSignal("Crawling"):Connect(update),
		player:GetAttributeChangedSignal("Carrying"):Connect(update),
	}
	character.Destroying:Once(function()
		for _, signal in signals do
			signal:Disconnect()
		end
	end)
	update()
end

player.CharacterAdded:Connect(watch)
if player.Character then
	watch(player.Character)
end

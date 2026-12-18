local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local COLOR = {
	djAccent = Color3.fromRGB(100, 180, 255),
	autoAccent = Color3.fromRGB(150, 150, 165),
	label = Color3.fromRGB(150, 150, 165),
}
local PULSE_TWEEN = TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

local stateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_StateSync")
local banner = script.Parent:WaitForChild("Banner")
local stroke = banner:WaitForChild("UIStroke")
local dot = banner:WaitForChild("Dot")
local label = banner:WaitForChild("Label")
local nameLabel = banner:WaitForChild("DJName")

local pulse: Tween? = nil
local currentDJName: string? = nil

local function startPulse()
	if pulse then
		return
	end
	pulse = TweenService:Create(dot, PULSE_TWEEN, { BackgroundTransparency = 0.6 })
	pulse:Play()
end

local function stopPulse()
	if pulse then
		pulse:Cancel()
		pulse = nil
	end
	dot.BackgroundTransparency = 0
end

local function setLive(djName: string?)
	currentDJName = djName
	local accent = if djName then COLOR.djAccent else COLOR.autoAccent
	label.Text = if djName then "NOW PLAYING" else "AUTO DJ"
	label.TextColor3 = if djName then COLOR.djAccent else COLOR.label
	nameLabel.Text = djName or ""
	nameLabel.Visible = djName ~= nil
	dot.BackgroundColor3 = accent
	stroke.Color = accent
	if djName then
		startPulse()
	else
		stopPulse()
	end
end

setLive(nil)

stateSync.OnClientEvent:Connect(function(state)
	if type(state) ~= "table" then
		return
	end
	local djName = if state.autoDJ == true then nil else state.djName
	if djName ~= currentDJName then
		setLive(djName)
	end
end)

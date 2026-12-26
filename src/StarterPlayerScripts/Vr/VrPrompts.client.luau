local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Vr")).Prompts
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))

local function isHidden(prompt: ProximityPrompt): boolean
	local station = prompt.Parent
	if not station or not station.Parent or station.Parent.Name ~= "Stations" then
		return false
	end
	for _, game in Config.Hidden do
		if string.find(station.Name, game, 1, true) == 1 then
			return true
		end
	end
	return false
end

local function adapt(instance: Instance)
	if not instance:IsA("ProximityPrompt") then
		return
	end
	if instance.GamepadKeyCode == Config.From then
		instance.GamepadKeyCode = Config.To
	end
	if isHidden(instance) then
		instance.MaxActivationDistance = 0
	end
end

Headset.whenOn(function()
	Workspace.DescendantAdded:Connect(adapt)
	for _, instance in Workspace:QueryDescendants("ProximityPrompt") do
		adapt(instance)
	end
end)

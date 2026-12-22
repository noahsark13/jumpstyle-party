local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))

local group = SoundService:WaitForChild("Effects") :: SoundGroup

local function route(instance: Instance)
	if instance:IsA("Sound") and not instance.SoundGroup then
		instance.SoundGroup = group
	end
end

for _, root in { Workspace, SoundService } do
	root.DescendantAdded:Connect(route)
	for _, instance in root:GetDescendants() do
		route(instance)
	end
end

PlayerSettings.observe("Effects", function()
	group.Volume = PlayerSettings.volume("Effects")
end)

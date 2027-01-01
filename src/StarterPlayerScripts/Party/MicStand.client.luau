--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("MicStand"))

local player = Players.LocalPlayer

local function hideOwnVoice(link: Instance)
	if not link:IsA("Wire") then
		return
	end
	local function check()
		local source = link.SourceInstance
		if source and source:IsA("AudioDeviceInput") and source.Player == player then
			link.TargetInstance = nil
		end
	end
	link:GetPropertyChangedSignal("SourceInstance"):Connect(check)
	link:GetPropertyChangedSignal("TargetInstance"):Connect(check)
	check()
end

local function follow(corner: Instance)
	local voices = corner:WaitForChild("MicVoices", math.huge)
	voices.ChildAdded:Connect(hideOwnVoice)
	for _, link in voices:GetChildren() do
		hideOwnVoice(link)
	end
	local room = voices:WaitForChild("MicRoom") :: AudioFader
	local function hear()
		room.Volume = player:GetAttribute(Config.QuietAttribute) or 0
	end
	player:GetAttributeChangedSignal(Config.QuietAttribute):Connect(hear)
	hear()
end

for _, corner in CollectionService:GetTagged(Config.Tag) do
	task.spawn(follow, corner)
end
CollectionService:GetInstanceAddedSignal(Config.Tag):Connect(follow)

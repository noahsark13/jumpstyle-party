local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UiSounds"))

type Entry = { Id: string, From: number, To: number, Volume: number, HighGain: number, Gap: number }

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local boughtRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Shop_Bought") :: RemoteEvent

local function ready(name: string, entry: Entry): () -> ()
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = entry.Id
	sound.Volume = entry.Volume
	sound.PlaybackRegionsEnabled = true
	sound.PlaybackRegion = NumberRange.new(entry.From, entry.To)
	local tone = Instance.new("EqualizerSoundEffect")
	tone.LowGain = 0
	tone.MidGain = 0
	tone.HighGain = entry.HighGain
	tone.Parent = sound
	sound.SoundGroup = SoundService:WaitForChild(Config.Group) :: SoundGroup
	sound.Parent = SoundService
	task.spawn(ContentProvider.PreloadAsync, ContentProvider, { sound })
	local playedAt = -math.huge
	return function()
		if os.clock() - playedAt >= entry.Gap then
			playedAt = os.clock()
			sound.TimePosition = entry.From
			sound:Play()
		end
	end
end

local tap = ready("UiTap", Config.Tap)
local till = ready("UiTill", Config.Till)
local ding = ready("UiDing", Config.Ding)

local function isSilent(button: GuiButton): boolean
	local gui = button:FindFirstAncestorWhichIsA("LayerCollector")
	return button:GetAttribute(Config.SilentAttribute) == true
		or (gui ~= nil and table.find(Config.SilentGuis, gui.Name) ~= nil)
end

local function watch(instance: Instance)
	if instance:IsA("GuiButton") then
		instance.Activated:Connect(function()
			if not isSilent(instance) then
				tap()
			end
		end)
	end
end

playerGui.DescendantAdded:Connect(watch)
for _, instance in playerGui:GetDescendants() do
	watch(instance)
end
boughtRemote.OnClientEvent:Connect(function()
	till()
	ding()
end)

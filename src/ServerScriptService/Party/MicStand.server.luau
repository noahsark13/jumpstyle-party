--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.MicStand)

local function wire(source: Instance, target: Instance, parent: Instance): Wire
	local link = Instance.new("Wire")
	link.SourceInstance = source
	link.TargetInstance = target
	link.Parent = parent
	return link
end

local function build(className: string, name: string, settings: { [string]: any }, parent: Instance): any
	local node = Instance.new(className) :: any
	node.Name = name
	for property, value in settings do
		node[property] = value
	end
	node.Parent = parent
	return node
end

local function isAt(area: BasePart, player: Player): boolean
	local character = player.Character
	local root = character and character.PrimaryPart
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local offset = area.CFrame:PointToObjectSpace(root.Position)
	local half = area.Size / 2
	return math.abs(offset.X) <= half.X and math.abs(offset.Y) <= half.Y and math.abs(offset.Z) <= half.Z
end

local function run(corner: Model)
	local area = corner:WaitForChild("MicArea") :: BasePart
	local speaker = corner:WaitForChild("SpeakerBox") :: BasePart
	local light = corner:WaitForChild("Live") :: BasePart

	local voices = Instance.new("Folder")
	voices.Name = "MicVoices"
	voices.Parent = corner
	local gain = build("AudioFader", "MicGain", { Volume = Config.Gain }, voices)
	local compressor = build("AudioCompressor", "MicCompressor", Config.Compressor, voices)
	local reverb = build("AudioReverb", "MicReverb", Config.Reverb, voices)
	local room = build("AudioFader", "MicRoom", { Volume = 0 }, voices)
	local emitter = build("AudioEmitter", "MicEmitter", {}, speaker) :: AudioEmitter
	emitter:SetDistanceAttenuation(Config.Falloff)
	wire(gain, compressor, voices)
	wire(compressor, reverb, voices)
	wire(reverb, room, voices)
	wire(room, emitter, voices)

	local live: { [Player]: Wire } = {}
	while corner.Parent do
		for player, link in live do
			if not player.Parent or not link.SourceInstance or not isAt(area, player) then
				link:Destroy()
				live[player] = nil
			end
		end
		for _, player in Players:GetPlayers() do
			if not live[player] and isAt(area, player) then
				local device = player:FindFirstChildWhichIsA("AudioDeviceInput")
				if device then
					live[player] = wire(device, gain, voices)
				end
			end
		end
		light.Color = if next(live) then Config.Light.On else Config.Light.Off
		task.wait(Config.CheckSeconds)
	end
end

for _, corner in CollectionService:GetTagged(Config.Tag) do
	if corner:IsA("Model") and corner:IsDescendantOf(workspace) then
		task.spawn(run, corner)
	end
end

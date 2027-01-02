--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.DJ).Mic

local DJMic = {}

local folder: Instance? = nil
local entry: Instance? = nil
local duck: AudioCompressor? = nil
local holder: Player? = nil
local link: Wire? = nil

local function wire(source: Instance, target: Instance, pin: string, parent: Instance): Wire
	local made = Instance.new("Wire")
	made.SourceInstance = source
	made.TargetInstance = target
	made.TargetName = pin
	made.Parent = parent
	return made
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

local function deviceOf(player: Player): AudioDeviceInput?
	return player:FindFirstChildWhichIsA("AudioDeviceInput")
end

function DJMic.start(parent: Instance, output: Instance, musicDuck: AudioCompressor)
	local gain = build("AudioFader", "DJ_VoiceGain", { Volume = Config.Gain }, parent)
	local compressor = build("AudioCompressor", "DJ_VoiceCompressor", Config.Compressor, parent)
	local reverb = build("AudioReverb", "DJ_VoiceReverb", Config.Reverb, parent)
	local filter = build("AudioFilter", "DJ_VoiceFilter", {
		FilterType = Enum.AudioFilterType.Lowpass24dB,
		Bypass = true,
	}, parent)
	local fader = build("AudioFader", "DJ_VoiceFader", { Volume = Config.Volume }, parent)
	wire(gain, compressor, "Input", parent)
	wire(compressor, reverb, "Input", parent)
	wire(reverb, filter, "Input", parent)
	wire(filter, fader, "Input", parent)
	wire(fader, output, "Input", parent)
	wire(compressor, musicDuck, "Sidechain", parent)
	folder = parent
	entry = gain
	duck = musicDuck
end

function DJMic.set(player: Player?)
	if player and not deviceOf(player) then
		player = nil
	end
	holder = player
	if link then
		link:Destroy()
		link = nil
	end
	if duck then
		duck.Bypass = player == nil
	end
	if folder then
		folder:SetAttribute(Config.Attribute, if player then player.UserId else nil)
	end
	DJMic.step()
end

function DJMic.step()
	if not holder or not folder or not entry then
		return
	end
	local device = deviceOf(holder)
	if not device then
		DJMic.set(nil)
	elseif not link then
		link = wire(device, entry, "Input", folder)
	elseif link.SourceInstance ~= device then
		link.SourceInstance = device
	end
end

return DJMic

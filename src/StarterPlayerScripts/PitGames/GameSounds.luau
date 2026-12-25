local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("GameSounds"))

local GameSounds = {}

local random = Random.new()
local templates: { [string]: { Sound } } = {}
local previous: { [string]: number } = {}
local free: { [string]: number } = {}
local playing = 0

local folder = Instance.new("Folder")
folder.Name = "GameSounds"
for name, entry in Config.Sounds do
	templates[name] = {}
	for index, clip in entry.clips do
		local sound = Instance.new("Sound")
		sound.Name = name
		sound.SoundId = clip.id
		sound.Volume = entry.loudness * Config.Loudness / clip.level
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = NumberRange.new(clip.from, clip.to)
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = Config.FullVolumeDistance
		sound.RollOffMaxDistance = Config.HearDistance
		sound.SoundGroup = SoundService:WaitForChild("Effects") :: SoundGroup
		sound.Parent = folder
		templates[name][index] = sound
	end
end
folder.Parent = SoundService

task.spawn(function()
	ContentProvider:PreloadAsync(folder:GetChildren())
end)

local function pick(name: string): Sound
	local list = templates[name]
	local index = random:NextInteger(1, #list)
	if #list > 1 and index == previous[name] then
		index = index % #list + 1
	end
	previous[name] = index
	return list[index]
end

local function start(name: string, position: Vector3, share: number)
	if playing >= Config.Voices then
		return
	end
	local entry = Config.Sounds[name]
	local spot = Instance.new("Attachment")
	spot.Name = "GameSound"
	spot.Parent = Workspace.Terrain
	spot.WorldPosition = position
	local sound = pick(name):Clone()
	sound.Volume *= share
	sound.PlaybackSpeed = entry.pitch * (1 + random:NextNumber(-entry.spread, entry.spread))
	sound.Parent = spot
	playing += 1
	sound:Play()
	local region = sound.PlaybackRegion
	task.delay((region.Max - region.Min) / sound.PlaybackSpeed + Config.TailSeconds, function()
		playing -= 1
		spot:Destroy()
	end)
end

function GameSounds.play(name: string, position: Vector3, strength: number?)
	local entry = Config.Sounds[name]
	local share = math.clamp(strength or 1, 0, 1) ^ entry.curve
	if share < Config.Quietest then
		return
	end
	if (Workspace.CurrentCamera.CFrame.Position - position).Magnitude > Config.HearDistance then
		return
	end
	local now = os.clock()
	local wait = math.max((free[name] or 0) - now, 0)
	if wait > entry.gap * entry.queue then
		return
	end
	free[name] = now + wait + entry.gap
	if wait > 0 then
		task.delay(wait, start, name, position, share)
	else
		start(name, position, share)
	end
end

return GameSounds

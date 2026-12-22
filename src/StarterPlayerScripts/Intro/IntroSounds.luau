local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local configs = ReplicatedStorage:WaitForChild("Config")
local Config = require(configs:WaitForChild("Intro"))
local Footsteps = require(configs:WaitForChild("Footsteps"))

local IntroSounds = {}

function IntroSounds.start()
	local folder = Instance.new("Folder")
	folder.Name = "Intro"
	local sounds: { [string]: Sound } = {}
	for name, entry in Config.Sounds do
		local sound = Instance.new("Sound")
		sound.Name = name
		sound.SoundId = entry.id
		sound.Volume = entry.volume
		sound.PlaybackSpeed = entry.speed
		sound.Looped = entry.looped
		sound.Parent = folder
		sounds[name] = sound
	end
	local surface = Footsteps.Sounds[Config.StepSurface]
	local step = Instance.new("Sound")
	step.Name = "Step"
	step.SoundId = surface.id
	step.Volume = surface.volume * Config.StepVolume
	step.Parent = folder
	folder.Parent = SoundService

	local function street(level: number)
		local sound = sounds.Street
		sound.Volume = Config.Sounds.Street.volume * level
		if level > 0 and not sound.IsPlaying then
			sound:Play()
		elseif level <= 0 and sound.IsPlaying then
			sound:Stop()
		end
	end

	local function footstep()
		step.PlaybackSpeed = surface.speed * (1 + (math.random() * 2 - 1) * Footsteps.PitchVariance)
		step.TimePosition = 0
		step:Play()
	end

	return {
		folder = folder,
		street = street,
		footstep = footstep,
		play = function(name: string)
			sounds[name]:Play()
		end,
		stop = function()
			folder:Destroy()
		end,
	}
end

return IntroSounds

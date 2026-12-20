local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Footsteps"))

local FOOT_NAMES = { "LeftFoot", "RightFoot" }
local STOCK_WALK_SOUND = "Running"
local PROBE_DROP = 1.5
local MAX_HIDDEN_LAYERS = 4

type Foot = { part: BasePart, low: number, high: number, lifted: boolean }
type Walker = {
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	own: boolean,
	feet: { Foot },
	lastStep: number,
}
type Voice = { sound: Sound, root: BasePart }

local walkers: { [Model]: Walker } = {}
local otherVoices: { Voice } = {}
local templates: { [string]: Sound } = {}

local function buildTemplates()
	local folder = Instance.new("Folder")
	folder.Name = "Footsteps"
	local preload = {}
	for name, entry in Config.Sounds do
		local sound = Instance.new("Sound")
		sound.Name = name
		sound.SoundId = entry.id
		sound.Volume = entry.volume
		sound.PlaybackSpeed = entry.speed
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = Config.FullVolumeDistance
		sound.RollOffMaxDistance = Config.HearDistance
		sound.Parent = folder
		templates[name] = sound
		table.insert(preload, sound)
	end
	folder.Parent = SoundService
	ContentProvider:PreloadAsync(preload)
end

local function surfaceName(hit: RaycastResult): string
	local parent = hit.Instance.Parent
	return (parent and Config.Groups[parent.Name])
		or Config.Parts[hit.Instance.Name]
		or Config.Materials[hit.Material.Name]
		or Config.Default
end

local function surfaceUnder(walker: Walker): string?
	local root = walker.root
	local reach = Vector3.new(0, -(walker.humanoid.HipHeight + root.Size.Y / 2 + PROBE_DROP), 0)
	local ignored: { Instance } = { walker.character }
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	for _ = 1, MAX_HIDDEN_LAYERS do
		params.FilterDescendantsInstances = ignored
		local hit = Workspace:Raycast(root.Position, reach, params)
		if not hit then
			return nil
		end
		if hit.Instance.Transparency < 1 then
			return surfaceName(hit)
		end
		table.insert(ignored, hit.Instance)
	end
	return nil
end

local function cameraDistance(root: BasePart): number
	return (root.Position - Workspace.CurrentCamera.CFrame.Position).Magnitude
end

local function claimVoice(root: BasePart): boolean
	for index = #otherVoices, 1, -1 do
		if not otherVoices[index].sound.Parent then
			table.remove(otherVoices, index)
		end
	end
	if #otherVoices < Config.MaxOtherVoices then
		return true
	end
	local farthest, farthestDistance = nil, cameraDistance(root)
	for index, voice in otherVoices do
		local distance = cameraDistance(voice.root)
		if distance > farthestDistance then
			farthest, farthestDistance = index, distance
		end
	end
	if not farthest then
		return false
	end
	otherVoices[farthest].sound:Destroy()
	table.remove(otherVoices, farthest)
	return true
end

local function playStep(walker: Walker)
	local surface = surfaceUnder(walker)
	if not surface or not (walker.own or claimVoice(walker.root)) then
		return
	end
	local sound = templates[surface]:Clone()
	sound.Name = "Footstep"
	sound.PlaybackSpeed *= 1 + (math.random() * 2 - 1) * Config.PitchVariance
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound.Parent = walker.root
	sound:Play()
	if not walker.own then
		table.insert(otherVoices, { sound = sound, root = walker.root })
	end
end

local function footLanded(foot: Foot, root: BasePart, dt: number): boolean
	local height = root.CFrame:PointToObjectSpace(foot.part.Position).Y
	foot.low = math.min(height, foot.low + Config.EnvelopeDecay * dt)
	foot.high = math.max(height, foot.high - Config.EnvelopeDecay * dt)
	local lift = foot.high - foot.low
	if lift < Config.MinFootLift then
		return false
	end
	local rise = (height - foot.low) / lift
	if rise > Config.LiftedAt then
		foot.lifted = true
	elseif foot.lifted and rise < Config.PlantedAt then
		foot.lifted = false
		return true
	end
	return false
end

local function updateWalker(walker: Walker, dt: number)
	local velocity = walker.root.AssemblyLinearVelocity
	local moving = Vector3.new(velocity.X, 0, velocity.Z).Magnitude >= Config.MinSpeed and not walker.humanoid.Sit
	for _, foot in walker.feet do
		local landed = footLanded(foot, walker.root, dt)
		local now = os.clock()
		if landed and moving and now - walker.lastStep >= Config.MinStepGap then
			walker.lastStep = now
			playStep(walker)
		end
	end
end

local function trackCharacter(player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local feet = {}
	for _, name in FOOT_NAMES do
		local part = character:WaitForChild(name) :: BasePart
		local height = root.CFrame:PointToObjectSpace(part.Position).Y
		table.insert(feet, { part = part, low = height, high = height, lifted = false })
	end
	if not character:IsDescendantOf(Workspace) then
		return
	end
	walkers[character] = {
		character = character,
		root = root,
		humanoid = humanoid,
		own = player == Players.LocalPlayer,
		feet = feet,
		lastStep = 0,
	}
	local stockWalk = root:WaitForChild(STOCK_WALK_SOUND) :: Sound
	stockWalk.Volume = 0
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		trackCharacter(player, character)
	end)
	player.CharacterRemoving:Connect(function(character)
		walkers[character] = nil
	end)
	if player.Character then
		task.spawn(trackCharacter, player, player.Character)
	end
end

task.spawn(buildTemplates)
Players.PlayerAdded:Connect(watchPlayer)
for _, player in Players:GetPlayers() do
	watchPlayer(player)
end

RunService.Heartbeat:Connect(function(dt)
	for character, walker in walkers do
		if not character:IsDescendantOf(Workspace) then
			walkers[character] = nil
		elseif walker.own or cameraDistance(walker.root) <= Config.HearDistance then
			updateWalker(walker, dt)
		end
	end
end)

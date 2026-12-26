--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("SteadyBody"))

local CALM = "Animation1"

type Still = { animator: Animator, id: string, track: AnimationTrack }

local SteadyBody = {}

local localPlayer = Players.LocalPlayer
local wanted = false
local still: Still? = nil

local function digits(id: string): string?
	return string.match(id, "%d+")
end

local function idlesOf(character: Model): (Animation?, { [string]: boolean })
	local ids = {}
	local animate = character:FindFirstChild("Animate")
	local idle = animate and animate:FindFirstChild("idle")
	if not idle then
		return nil, ids
	end
	for _, animation in idle:GetChildren() do
		local id = animation:IsA("Animation") and digits(animation.AnimationId)
		if id then
			ids[id] = true
		end
	end
	local calm = idle:FindFirstChild(CALM)
	return if calm and calm:IsA("Animation") then calm else nil, ids
end

local function isIdling(animator: Animator, ids: { [string]: boolean }): boolean
	for _, track in animator:GetPlayingAnimationTracks() do
		local animation = track.Animation
		local id = animation and digits(animation.AnimationId)
		if id and ids[id] and track.IsPlaying and not (still and track == still.track) then
			return true
		end
	end
	return false
end

local function release()
	if still and still.track.IsPlaying then
		still.track:Stop(Config.FadeOutSeconds)
	end
end

local function stillOf(animator: Animator, calm: Animation): Still
	local current = still
	if current and current.animator == animator and current.id == calm.AnimationId then
		return current
	end
	release()
	local track = animator:LoadAnimation(calm)
	track.Priority = Enum.AnimationPriority.Idle
	track.Looped = true
	local made: Still = { animator = animator, id = calm.AnimationId, track = track }
	still = made
	return made
end

local function step()
	local hold = wanted
	wanted = false
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not (hold and character and animator) then
		release()
		return
	end
	local calm, ids = idlesOf(character)
	if not calm or not isIdling(animator, ids) then
		release()
		return
	end
	local track = stillOf(animator, calm).track
	if not track.IsPlaying then
		track:Play(Config.FadeInSeconds, 1, 0)
	end
end

function SteadyBody.hold(character: Model)
	if character == localPlayer.Character then
		wanted = true
	end
end

RunService.Heartbeat:Connect(step)

return SteadyBody

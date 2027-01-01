local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BeatClock = require(script.Parent.BeatClock)
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Dances"))

local player = Players.LocalPlayer

local Dancer = {}

local changed = Instance.new("BindableEvent")
local track: AnimationTrack? = nil
local current: number? = nil
local syncedAt = 0
local leader: AnimationTrack? = nil

Dancer.Changed = changed.Event

function Dancer.current(): number?
	return current
end

function Dancer.stop()
	if not current then
		return
	end
	current = nil
	leader = nil
	if track then
		track:Stop(Config.FadeSeconds)
		track:Destroy()
		track = nil
	end
	changed:Fire()
end

function Dancer.canDance(humanoid: Humanoid): boolean
	return humanoid.Health > 0
		and not humanoid.Sit
		and not player:GetAttribute("Down")
		and not player:GetAttribute("Carrying")
		and not player:GetAttribute("GameView")
		and not player:GetAttribute("CameraUp")
end

function Dancer.play(index: number)
	local slot = Config.Slots[index]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if slot.Id == 0 or not animator or not Dancer.canDance(humanoid) then
		return
	end
	Dancer.stop()
	local animation = Instance.new("Animation")
	animation.AnimationId = `rbxassetid://{slot.Id}`
	local made = animator:LoadAnimation(animation)
	made.Looped = true
	made.Priority = Enum.AnimationPriority.Action
	made:Play(Config.FadeSeconds)
	track = made
	current = index
	syncedAt = 0
	changed:Fire()
end

function Dancer.follow(index: number, theirs: AnimationTrack)
	if current ~= index then
		Dancer.play(index)
	end
	if current == index then
		leader = theirs
	end
end

function Dancer.unfollow()
	leader = nil
end

local function copyLeader(playing: AnimationTrack)
	if not leader or not leader.IsPlaying or leader.Length <= 0 then
		return
	end
	if math.abs(playing.Speed - leader.Speed) > 0.001 then
		playing:AdjustSpeed(leader.Speed)
	end
	local off = math.abs(playing.TimePosition - leader.TimePosition)
	if math.min(off, playing.Length - off) > Config.SyncTolerance then
		playing.TimePosition = leader.TimePosition
	end
end

function Dancer.align(playing: AnimationTrack, index: number): boolean
	local bpm, beat = BeatClock.read()
	if not bpm or playing.Length <= 0 then
		return false
	end
	local beats = Config.Slots[index].Beats
	local speed = playing.Length * bpm / (60 * beats)
	if speed < Config.SlowestSpeed or speed > Config.FastestSpeed then
		return false
	end
	local CatchUp = Config.CatchUp
	local share = beat / beats - playing.TimePosition / playing.Length
	local behind = (share - math.round(share)) * beats
	if math.abs(behind) > CatchUp.JumpBeats then
		playing.TimePosition = beat % beats / beats * playing.Length
	elseif math.abs(behind) * 60 / bpm > Config.SyncTolerance then
		speed *= 1 + math.clamp(behind / CatchUp.Beats, -CatchUp.Most, CatchUp.Most)
	end
	if math.abs(playing.Speed - speed) > 0.001 then
		playing:AdjustSpeed(speed)
	end
	return true
end

local function keepTime(playing: AnimationTrack, index: number)
	local now = os.clock()
	if playing.Length <= 0 or now - syncedAt < Config.SyncEverySeconds then
		return
	end
	syncedAt = now
	if not Dancer.align(playing, index) then
		copyLeader(playing)
	end
end

RunService.Heartbeat:Connect(function()
	if not current then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or not track or not Dancer.canDance(humanoid) or humanoid.Jump then
		Dancer.stop()
		return
	end
	keepTime(track, current)
end)

return Dancer

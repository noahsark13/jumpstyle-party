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

Dancer.Changed = changed.Event

function Dancer.current(): number?
	return current
end

function Dancer.stop()
	if not current then
		return
	end
	current = nil
	if track then
		track:Stop(Config.FadeSeconds)
		track:Destroy()
		track = nil
	end
	changed:Fire()
end

local function canDance(humanoid: Humanoid): boolean
	return humanoid.Health > 0
		and not humanoid.Sit
		and not player:GetAttribute("PassedOut")
		and not player:GetAttribute("GameView")
		and not player:GetAttribute("CameraUp")
end

function Dancer.play(index: number)
	local slot = Config.Slots[index]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if slot.Id == 0 or not animator or not canDance(humanoid) then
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

local function keepTime(playing: AnimationTrack, beats: number)
	local bpm, beat = BeatClock.read()
	if not bpm or playing.Length <= 0 then
		return
	end
	local speed = playing.Length * bpm / (60 * beats)
	if speed < Config.SlowestSpeed or speed > Config.FastestSpeed then
		return
	end
	if math.abs(playing.Speed - speed) > 0.001 then
		playing:AdjustSpeed(speed)
	end
	local now = os.clock()
	if now - syncedAt < Config.SyncEverySeconds then
		return
	end
	syncedAt = now
	local wanted = beat % beats / beats * playing.Length
	local off = math.abs(playing.TimePosition - wanted)
	if math.min(off, playing.Length - off) > Config.SyncTolerance then
		playing.TimePosition = wanted
	end
end

RunService.Heartbeat:Connect(function()
	if not current then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		not humanoid
		or not track
		or not canDance(humanoid)
		or humanoid.MoveDirection.Magnitude > Config.MoveToStop
		or humanoid.Jump
	then
		Dancer.stop()
		return
	end
	keepTime(track, Config.Slots[current].Beats)
end)

return Dancer

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("WashTaps"))

local TAP_TAG = "WashTap"
local ON_ATTRIBUTE = "On"
local POOL_START = 0.05

type Tap = {
	handle: BasePart,
	closed: CFrame,
	top: Attachment,
	bottom: Attachment,
	high: Vector3,
	low: Vector3,
	instance: Instance,
	stream: BasePart,
	drops: ParticleEmitter,
	pool: BasePart,
	poolThickness: number,
	change: number,
	connection: RBXScriptConnection,
}

local turn = TweenInfo.new(Config.TurnSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
local fall = TweenInfo.new(Config.FallSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local spread = TweenInfo.new(Config.PoolSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local fade = TweenInfo.new(Config.SoundSeconds)

local taps: { [Instance]: Tap } = {}
local loading: { [Instance]: boolean } = {}

local function showStream(tap: Tap, isShown: boolean)
	for _, child in tap.stream:GetChildren() do
		if child:IsA("Beam") then
			child.Enabled = isShown
		end
	end
end

local function soundOf(tap: Tap): Sound?
	local spot = tap.instance:FindFirstChild("Spot")
	return spot and spot:FindFirstChildOfClass("Sound")
end

local function poolSize(tap: Tap, width: number): Vector3
	return Vector3.new(tap.poolThickness, width, width)
end

local function turnOn(tap: Tap)
	tap.change += 1
	local change = tap.change
	TweenService:Create(tap.handle, turn, { CFrame = tap.closed * CFrame.Angles(0, math.rad(Config.TurnDegrees), 0) })
		:Play()
	local sound = soundOf(tap)
	if sound then
		sound:Play()
		TweenService:Create(sound, fade, { Volume = Config.SoundVolume }):Play()
	end
	tap.top.Position = tap.high
	tap.bottom.Position = tap.high
	showStream(tap, true)
	TweenService:Create(tap.bottom, fall, { Position = tap.low }):Play()
	task.wait(Config.FallSeconds)
	if tap.change ~= change then
		return
	end
	tap.drops.Enabled = true
	tap.pool.Transparency = tap.pool:GetAttribute("Clearness")
	TweenService:Create(tap.pool, spread, { Size = poolSize(tap, Config.PoolWidth) }):Play()
end

local function turnOff(tap: Tap)
	tap.change += 1
	local change = tap.change
	TweenService:Create(tap.handle, turn, { CFrame = tap.closed }):Play()
	local sound = soundOf(tap)
	if sound then
		TweenService:Create(sound, fade, { Volume = 0 }):Play()
	end
	TweenService:Create(tap.top, fall, { Position = tap.low }):Play()
	task.wait(Config.FallSeconds)
	if tap.change ~= change then
		return
	end
	showStream(tap, false)
	tap.drops.Enabled = false
	TweenService:Create(tap.pool, spread, { Size = poolSize(tap, POOL_START) }):Play()
	task.wait(Config.PoolSeconds)
	if tap.change ~= change then
		return
	end
	tap.pool.Transparency = 1
	if sound then
		sound:Stop()
	end
end

local function addTap(instance: Instance)
	if loading[instance] or taps[instance] or not instance:IsDescendantOf(Workspace) then
		return
	end
	loading[instance] = true
	local handle = instance:WaitForChild("Handle") :: BasePart
	local stream = instance:WaitForChild("Stream") :: BasePart
	local pool = instance:WaitForChild("Pool") :: BasePart
	local drops = instance:WaitForChild("Splash"):WaitForChild("Drops") :: ParticleEmitter
	local top = stream:WaitForChild("Top") :: Attachment
	local bottom = stream:WaitForChild("Bottom") :: Attachment
	loading[instance] = nil
	if not instance:IsDescendantOf(Workspace) then
		return
	end
	local tap: Tap
	tap = {
		handle = handle,
		closed = handle.CFrame,
		top = top,
		bottom = bottom,
		high = top.Position,
		low = bottom.Position,
		instance = instance,
		stream = stream,
		drops = drops,
		pool = pool,
		poolThickness = pool.Size.X,
		change = 0,
		connection = instance:GetAttributeChangedSignal(ON_ATTRIBUTE):Connect(function()
			if instance:GetAttribute(ON_ATTRIBUTE) then
				turnOn(tap)
			else
				turnOff(tap)
			end
		end),
	}
	taps[instance] = tap
	pool.Size = poolSize(tap, POOL_START)
	if instance:GetAttribute(ON_ATTRIBUTE) then
		task.spawn(turnOn, tap)
	end
end

local function removeTap(instance: Instance)
	local tap = taps[instance]
	if not tap then
		return
	end
	taps[instance] = nil
	tap.change += 1
	tap.connection:Disconnect()
	tap.handle.CFrame = tap.closed
	tap.top.Position = tap.high
	tap.bottom.Position = tap.low
end

CollectionService:GetInstanceAddedSignal(TAP_TAG):Connect(addTap)
CollectionService:GetInstanceRemovedSignal(TAP_TAG):Connect(removeTap)
for _, instance in CollectionService:GetTagged(TAP_TAG) do
	task.spawn(addTap, instance)
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Throwables"))
local GameSpots = require(script.Parent:WaitForChild("GameSpots"))

local Splat = Config.Splat

type Mark = {
	part: BasePart,
	decal: Decal,
	size: Vector3,
	host: BasePart?,
	offset: CFrame,
	seconds: number,
	slide: number,
	age: number,
}

local Splats = {}

local props = ReplicatedStorage:WaitForChild("PartyProps"):WaitForChild("Throw")
local random = Random.new()
local marks: { Mark } = {}

local function anchorAt(at: Vector3): Attachment
	local anchor = Instance.new("Attachment")
	anchor.Parent = Workspace.Terrain
	anchor.WorldPosition = at
	return anchor
end

function Splats.sound(at: Vector3, id: string, volume: number, pitch: number)
	local anchor = anchorAt(at)
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.PlaybackSpeed = pitch * random:NextNumber(1 - Splat.Spread, 1 + Splat.Spread)
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = Config.FullVolumeDistance
	sound.RollOffMaxDistance = Config.HearDistance
	sound.Parent = anchor
	sound.Ended:Once(function()
		anchor:Destroy()
	end)
	sound:Play()
end

local function burst(kind, at: Vector3, normal: Vector3)
	local anchor = props:WaitForChild(kind.Burst):Clone()
	anchor.Parent = Workspace.Terrain
	anchor.WorldCFrame = CFrame.lookAlong(at + normal * 0.1, normal)
	local longest = 0
	for _, emitter in anchor:GetChildren() do
		if emitter:IsA("ParticleEmitter") then
			longest = math.max(longest, emitter.Lifetime.Max)
			emitter:Emit(kind.BurstCount)
		end
	end
	task.delay(longest, anchor.Destroy, anchor)
end

local function flatOn(at: Vector3, normal: Vector3): CFrame
	local side = if math.abs(normal.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
	local right = side:Cross(normal).Unit
	return CFrame.fromMatrix(at + normal * Splat.Lift, right, normal)
		* CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
end

local function sceneParams(): RaycastParams
	local params = RaycastParams.new()
	local skipped: { Instance } = { Workspace.CurrentCamera }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(skipped, player.Character)
		end
	end
	params.FilterDescendantsInstances = skipped
	return params
end

local function isBacked(place: CFrame, width: number): boolean
	local params = sceneParams()
	local reach = width * Splat.FitReach
	local down = -place.UpVector * Splat.FitDepth * 2
	for _, side in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local from = place * (side * reach + Vector3.yAxis * Splat.FitDepth)
		if not Workspace:Raycast(from, down, params) then
			return false
		end
	end
	return true
end

local function fit(place: CFrame, width: number): number?
	for _, share in Splat.Fits do
		if isBacked(place, width * share) then
			return share
		end
	end
	return nil
end

function Splats.add(name: string, hit)
	local kind = Config.Kinds[name]
	local host: BasePart? = hit.part
	local at, normal = hit.at, hit.normal
	if host then
		at = host.CFrame:PointToWorldSpace(hit.spot)
		normal = host.CFrame:VectorToWorldSpace(hit.facing)
	end
	if not GameSpots.isPlaying() then
		burst(kind, at, normal)
	end
	Splats.sound(at, kind.Sounds[random:NextInteger(1, #kind.Sounds)], kind.Volume, kind.Pitch)
	if hit.onBody and not host or not hit.onBody and GameSpots.covers(at) then
		return
	end
	local source = props:WaitForChild(kind.Splat)
	local place = flatOn(at, normal)
	local steep = math.abs(normal.Y) < Splat.WallSteepest
	local scale = (if hit.onBody then Splat.BodyScale else Splat.WorldScale)
		* random:NextNumber(1 - Splat.Spread, 1 + Splat.Spread)
	local share = if hit.onBody then 1 else fit(place, source.Size.X * scale)
	if not share then
		return
	end
	local part = source:Clone()
	table.insert(marks, {
		part = part,
		decal = part.Decal,
		size = Vector3.new(source.Size.X * scale * share, source.Size.Y, source.Size.Z * scale * share),
		host = host,
		offset = if host then host.CFrame:ToObjectSpace(place) else place,
		seconds = if hit.onBody then Splat.BodySeconds else Splat.WorldSeconds,
		slide = if steep and not hit.onBody then kind.Slide else 0,
		age = 0,
	})
	part.Parent = Workspace.CurrentCamera
	if #marks > Splat.Most then
		table.remove(marks, 1).part:Destroy()
	end
end

local function isHidden(mark: Mark): boolean
	local host = mark.host
	if not host then
		return false
	end
	local mine = Players.LocalPlayer.Character
	return host.LocalTransparencyModifier >= 1 or (GameSpots.isPlaying() and mine ~= nil and host:IsDescendantOf(mine))
end

local function draw(mark: Mark)
	local popped = math.clamp(mark.age / Splat.PopSeconds, 0.1, 1)
	mark.part.Size = Vector3.new(mark.size.X * popped, mark.size.Y, mark.size.Z * popped)
	local share = mark.age / mark.seconds
	local place = if mark.host then mark.host.CFrame * mark.offset else mark.offset
	mark.part.CFrame = place - Vector3.yAxis * mark.slide * share * share
	mark.decal.Transparency = if isHidden(mark)
		then 1
		else math.clamp((mark.age - mark.seconds + Splat.FadeSeconds) / Splat.FadeSeconds, 0, 1)
end

function Splats.step(dt: number)
	for index = #marks, 1, -1 do
		local mark = marks[index]
		mark.age += dt
		if mark.age >= mark.seconds or (mark.host and not mark.host:IsDescendantOf(Workspace)) then
			table.remove(marks, index)
			mark.part:Destroy()
		else
			draw(mark)
		end
	end
end

return Splats

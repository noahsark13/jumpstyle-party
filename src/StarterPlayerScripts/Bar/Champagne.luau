--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("BottleService")).Champagne
local Poses = Config.Poses
local BottleAim = require(ReplicatedStorage:WaitForChild("Bar"):WaitForChild("BottleAim"))
local BuyerTag = require(script.Parent:WaitForChild("BuyerTag"))
local Drinking = require(ReplicatedStorage.Config:WaitForChild("Drinking"))
local barAction = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Bar_Action") :: RemoteEvent

local barware = ReplicatedStorage:WaitForChild("Barware")
local bottleTemplates = barware:WaitForChild("TableBottles")

type Cork = { model: Model, velocity: Vector3, spin: CFrame, born: number, landedAt: number? }
type Bottle = {
	model: Model,
	mouth: Attachment?,
	layers: { [string]: ParticleEmitter },
	sprayFrom: number,
	sprayUntil: number,
	share: number,
	hiss: Sound?,
	slosh: Sound?,
	extras: { Instance },
	extrasUntil: number,
	connections: { RBXScriptConnection },
	aim: Vector3,
	aimAt: number,
	sentAim: Vector3,
	sentAt: number,
}

local Champagne = {}

local bottles: { [Model]: Bottle } = {}
local corks: { Cork } = {}
local random = Random.new()
local corkParams = RaycastParams.new()
corkParams.FilterType = Enum.RaycastFilterType.Exclude
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude

local function between(range: { least: number, most: number }, share: number): number
	return range.least + (range.most - range.least) * share
end

local function makeSound(parent: Instance, info, looped: boolean): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = info.id
	sound.Volume = info.volume
	sound.PlaybackSpeed = (info.speed or 1) * random:NextNumber(0.95, 1.06)
	sound.Looped = looped
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMaxDistance = 60
	sound.RollOffMinDistance = 8
	sound.Parent = parent
	if not looped then
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	end
	sound:Play()
	return sound
end

local function foamOf(model: Model): { Color3 }
	return if model.Name == "Rose" then Config.roseFoam else Config.foam
end

local function textureOf(name: string): string
	local id = Config.textures[name]
	return if id and id ~= "" then id else Drinking.Textures.Smoke
end

local function makeLayer(mouth: Attachment, name: string, info, colors: { Color3 }): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Spray" .. name
	emitter.Texture = textureOf(info.texture)
	if info.grid and Config.textures[info.texture] ~= "" then
		emitter.FlipbookLayout = Enum.ParticleFlipbookLayout[info.grid]
		emitter.FlipbookMode = if info.along
			then Enum.ParticleFlipbookMode.Random
			else Enum.ParticleFlipbookMode.OneShot
	end
	emitter.Color = ColorSequence.new(colors[1], colors[#colors])
	emitter.Size = NumberSequence.new(info.size[1], info.size[2])
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, info.clear),
		NumberSequenceKeypoint.new(0.7, info.clear + (1 - info.clear) * 0.4),
		NumberSequenceKeypoint.new(1, 1),
	})
	if info.along then
		emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
		emitter.Rotation = NumberRange.new(90)
	else
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-40, 40)
	end
	emitter.LightInfluence = 0.5
	emitter.LightEmission = 0.15
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Speed = NumberRange.new(info.speed[1], info.speed[2])
	emitter.SpreadAngle = Vector2.new(info.spread, info.spread)
	emitter.Lifetime = NumberRange.new(info.lifetime[1], info.lifetime[2])
	emitter.Acceleration = Vector3.new(0, -info.gravity, 0)
	emitter.Drag = info.drag
	emitter.Rate = 0
	emitter.Parent = mouth
	return emitter
end

local function upright(at: Vector3, up: Vector3): CFrame
	local right = up:Cross(Vector3.yAxis)
	right = if right.Magnitude > 0.01 then right.Unit else Vector3.xAxis
	return CFrame.fromMatrix(at, right, up)
end

local function holderRoot(model: Model): BasePart?
	local holder = Players:GetPlayerByUserId((model:GetAttribute("Holder") :: number?) or 0)
	local character = holder and holder.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function launchCork(bottle: Bottle, share: number, scale: number)
	local mouth = bottle.mouth
	if not mouth then
		return
	end
	local root = holderRoot(bottle.model)
	local from, up = mouth.WorldPosition, mouth.WorldCFrame.UpVector
	if root then
		local pose = Champagne.pose(bottle.model, root, os.clock(), false) or root.CFrame
		up = pose.UpVector
		from = pose.Position + up * ((bottle.model:GetAttribute("Height") :: number) + 0.05)
	end
	local cork = bottleTemplates:WaitForChild("Cork"):Clone()
	if scale ~= 1 then
		cork:ScaleTo(scale)
	end
	for _, part in cork:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	local wobble = Vector3.new(random:NextNumber(-1, 1), random:NextNumber(-1, 1), random:NextNumber(-1, 1)) * 0.12
	local speed = between(Config.corkSpeed, share)
	cork:PivotTo(upright(from, up))
	cork.Parent = Workspace
	table.insert(corks, {
		model = cork,
		velocity = (up + wobble).Unit * speed,
		spin = CFrame.Angles(random:NextNumber(8, 16), random:NextNumber(-4, 4), random:NextNumber(-6, 6)),
		born = os.clock(),
	})
end

local function addSparkler(bottle: Bottle, endsAt: number)
	local model = bottle.model
	local glass = model.PrimaryPart
	if not glass then
		return
	end
	local height = model:GetAttribute("Height") :: number
	local base = model:GetPivot()
		* CFrame.new(Config.sparklerAt.X, Config.sparklerAt.Y * height, Config.sparklerAt.Z)
		* CFrame.Angles(0, 0, -math.rad(Config.sparklerLean))
	local stick = Instance.new("Part")
	stick.Name = "Sparkler"
	stick.Shape = Enum.PartType.Cylinder
	stick.Size = Vector3.new(0.55, 0.025, 0.025)
	stick.Material = Enum.Material.Metal
	stick.Color = Color3.fromRGB(110, 110, 116)
	stick.Anchored = true
	stick.CanCollide = false
	stick.CanQuery = false
	stick.CanTouch = false
	stick.CastShadow = false
	stick.CFrame = base * CFrame.new(0, 0.27, 0) * CFrame.Angles(0, 0, math.pi / 2)
	local tip = Instance.new("Attachment")
	tip.Position = Vector3.new(0.26, 0, 0)
	tip.Parent = stick
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = Drinking.Textures.Sparkle
	sparks.Color = ColorSequence.new(Config.sparks[1], Config.sparks[#Config.sparks])
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(1, 0) })
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Brightness = 3
	sparks.Rate = 90
	sparks.Lifetime = NumberRange.new(0.25, 0.6)
	sparks.Speed = NumberRange.new(2, 6)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Acceleration = Vector3.new(0, -8, 0)
	sparks.Parent = tip
	local light = Instance.new("PointLight")
	light.Color = Config.sparks[1]
	light.Brightness = 2
	light.Range = 7
	light.Parent = tip
	stick.Parent = model
	local buyer = model:GetAttribute("Buyer") :: string
	local tag = BuyerTag.make(glass, Vector3.yAxis * (height * 0.5 + 0.9), buyer)
	tag.Parent = model
	table.insert(bottle.extras, stick)
	table.insert(bottle.extras, tag)
	bottle.extrasUntil = endsAt
end

local function onPopped(bottle: Bottle, fresh: boolean)
	local model = bottle.model
	local poppedAt = model:GetAttribute("PoppedAt") :: number?
	local mouth = bottle.mouth
	if not poppedAt or not mouth then
		return
	end
	local share = math.max(Config.sprayLeast, (model:GetAttribute("Spray") :: number?) or 0)
	local seconds = between(Config.spraySeconds, share)
	local since = Workspace:GetServerTimeNow() - poppedAt
	if since > seconds then
		return
	end
	bottle.sprayFrom = os.clock() - since
	bottle.sprayUntil = bottle.sprayFrom + seconds
	bottle.share = share
	local colors = foamOf(model)
	for name, info in Config.Spray do
		bottle.layers[name] = bottle.layers[name] or makeLayer(mouth, name, info, colors)
	end
	bottle.hiss = bottle.hiss or makeSound(mouth, Config.hissSound, true)
	if fresh then
		for name, info in Config.Spray do
			bottle.layers[name]:Emit(math.floor(info.burst * share))
		end
		makeSound(mouth, Config.popSound, false)
		local info = Config.Bottles[model:GetAttribute("Ingredient") :: string]
		launchCork(bottle, share, if info then info.cork else 1)
	end
end

function Champagne.add(model: Model)
	if not model:GetAttribute("Sealed") and not model:GetAttribute("PoppedAt") then
		return
	end
	local glass = model.PrimaryPart
	local bottle: Bottle = {
		model = model,
		mouth = glass and glass:FindFirstChild("Mouth") :: Attachment?,
		layers = {},
		sprayFrom = 0,
		sprayUntil = 0,
		share = 0,
		extras = {},
		extrasUntil = 0,
		connections = {},
		aim = BottleAim.forward(),
		aimAt = os.clock(),
		sentAim = BottleAim.forward(),
		sentAt = 0,
	}
	bottles[model] = bottle
	table.insert(
		bottle.connections,
		model:GetAttributeChangedSignal("PoppedAt"):Connect(function()
			onPopped(bottle, true)
		end)
	)
	onPopped(bottle, false)
	local arrivedAt = model:GetAttribute("ArrivedAt") :: number?
	if model:GetAttribute("Sparkler") and arrivedAt then
		local left = Config.sparklerSeconds - (Workspace:GetServerTimeNow() - arrivedAt)
		if left > 0 then
			addSparkler(bottle, os.clock() + left)
		end
	end
end

local function clearExtras(bottle: Bottle)
	for _, extra in bottle.extras do
		extra:Destroy()
	end
	table.clear(bottle.extras)
end

local function clearSpray(bottle: Bottle)
	for _, emitter in bottle.layers do
		emitter:Destroy()
	end
	table.clear(bottle.layers)
	if bottle.hiss then
		bottle.hiss:Destroy()
		bottle.hiss = nil
	end
end

local function detailAt(position: Vector3): number
	local Detail = Config.Detail
	local away = (Workspace.CurrentCamera.CFrame.Position - position).Magnitude
	local share = 1 - (away - Detail.near) / (Detail.far - Detail.near)
	return math.clamp(share, Detail.farShare, 1)
end

function Champagne.remove(model: Instance)
	local bottle = bottles[model :: Model]
	if not bottle then
		return
	end
	bottles[model :: Model] = nil
	if bottle.slosh then
		bottle.slosh:Destroy()
	end
	clearSpray(bottle)
	clearExtras(bottle)
	for _, connection in bottle.connections do
		connection:Disconnect()
	end
end

local function pointed(root: BasePart, at: Vector3, aim: Vector3, rise: number): CFrame
	local level = Vector3.new(aim.X, 0, aim.Z)
	level = if level.Magnitude > 0.01 then level.Unit else -Vector3.zAxis
	local pitch = math.asin(math.clamp(aim.Y, -1, 1)) + math.rad(rise)
	local up = root.CFrame:VectorToWorldSpace(level * math.cos(pitch) + Vector3.yAxis * math.sin(pitch))
	return upright(root.CFrame:PointToWorldSpace(at * (root.Size.Y / 2)), up)
end

local function mouseAim(root: BasePart): Vector3
	local camera = Workspace.CurrentCamera
	local mouse = UserInputService:GetMouseLocation()
	local ray = if Headset.on() then Headset.pointer() else camera:ViewportPointToRay(mouse.X, mouse.Y)
	local from = root.CFrame:PointToWorldSpace(Poses.ready * (root.Size.Y / 2))
	aimParams.FilterDescendantsInstances = { root.Parent :: Instance }
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * Poses.aimReach, aimParams)
	if hit and root.CFrame:PointToObjectSpace(hit.Position).Z < -Poses.aimNearest then
		return BottleAim.clamp(root.CFrame:VectorToObjectSpace(hit.Position - from))
	end
	local origin = root.CFrame:PointToObjectSpace(ray.Origin)
	local direction = root.CFrame:VectorToObjectSpace(ray.Direction)
	if math.abs(direction.Z) < 0.01 then
		return BottleAim.clamp(direction)
	end
	local along = (-Poses.aimPlane - origin.Z) / direction.Z
	if along <= 0 then
		return BottleAim.clamp(direction)
	end
	return BottleAim.clamp(origin + direction * along - root.CFrame:PointToObjectSpace(from))
end

local function sendAim(bottle: Bottle, root: BasePart, now: number)
	local turned = math.deg(math.acos(math.clamp(bottle.aim:Dot(bottle.sentAim), -1, 1)))
	if turned >= Poses.aimSendDegrees and now - bottle.sentAt >= Poses.aimSendGap then
		bottle.sentAim = bottle.aim
		bottle.sentAt = now
		barAction:FireServer("Aim", root.CFrame:VectorToWorldSpace(bottle.aim))
	end
end

local function stepAim(bottle: Bottle, root: BasePart, now: number)
	local dt = math.min(now - bottle.aimAt, 0.1)
	bottle.aimAt = now
	local mine = Players.LocalPlayer.Character ~= nil and root:IsDescendantOf(Players.LocalPlayer.Character)
	local wanted = if mine
		then mouseAim(root)
		else (bottle.model:GetAttribute("Aim") :: Vector3?) or BottleAim.forward()
	local blended = bottle.aim:Lerp(wanted, 1 - math.exp(-dt * Poses.aimFollow))
	bottle.aim = if blended.Magnitude > 0.01 then blended.Unit else wanted
	if mine then
		sendAim(bottle, root, now)
	end
end

local function shakePose(root: BasePart, model: Model, now: number): CFrame
	local pressure = (model:GetAttribute("Pressure") :: number?) or 0
	local height = model:GetAttribute("Height") :: number
	local wave = now * Poses.shakeRate * math.pi * 2
	local reach = Poses.shakeReach[1] + (Poses.shakeReach[2] - Poses.shakeReach[1]) * pressure
	local lean = math.rad(Poses.shakeLean + Poses.shakeWobble * math.sin(wave + 0.6))
	local up = root.CFrame:VectorToWorldSpace(Vector3.new(0, math.cos(lean), -math.sin(lean)))
	local middle = root.CFrame:PointToWorldSpace(Poses.shake * (root.Size.Y / 2))
	return upright(middle + up * (reach * math.sin(wave) - height / 2), up)
end

local function sprayPose(root: BasePart, bottle: Bottle, now: number): CFrame
	local t = now - bottle.sprayFrom
	local left = math.clamp(1 - t / (bottle.sprayUntil - bottle.sprayFrom), 0, 1)
	local shiver = Poses.jitter * bottle.share * left * (math.sin(t * 37) + 0.6 * math.sin(t * 53))
	local kick = math.max(0, 1 - t / Poses.kickSeconds) ^ 2
	local pose = pointed(root, Poses.ready, bottle.aim, kick * Poses.kickRise + shiver)
	return pose - pose.UpVector * kick * Poses.kickBack
end

function Champagne.pose(model: Model, root: BasePart, now: number, dancing: boolean): CFrame?
	local bottle = bottles[model]
	if not bottle then
		return nil
	elseif model:GetAttribute("Shaking") then
		bottle.aimAt = now
		return shakePose(root, model, now)
	elseif now < bottle.sprayUntil then
		stepAim(bottle, root, now)
		return sprayPose(root, bottle, now)
	elseif model:GetAttribute("Sealed") then
		stepAim(bottle, root, now)
		return if dancing then nil else pointed(root, Poses.ready, bottle.aim, 0)
	end
	return nil
end

local function fade(model: Model, share: number)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = share
		end
	end
end

local function stepCork(cork: Cork, dt: number): boolean
	local now = os.clock()
	local landed = cork.landedAt
	if now - cork.born > Config.corkSeconds or (landed and now - landed > Config.corkLanded + Config.corkFade) then
		cork.model:Destroy()
		return false
	elseif landed and now - landed > Config.corkLanded then
		fade(cork.model, (now - landed - Config.corkLanded) / Config.corkFade)
	end
	local from = cork.model:GetPivot()
	cork.velocity -= Vector3.yAxis * Config.corkGravity * dt
	local move = cork.velocity * dt
	corkParams.FilterDescendantsInstances = { cork.model, Workspace:FindFirstChild("BarItems") :: Instance }
	local hit = Workspace:Raycast(from.Position, move, corkParams)
	if hit then
		local normal = hit.Normal
		cork.velocity = (cork.velocity - 2 * cork.velocity:Dot(normal) * normal) * Config.corkBounce
		cork.model:PivotTo(from.Rotation + hit.Position + normal * 0.06)
		if normal.Y > 0.6 then
			cork.landedAt = cork.landedAt or now
			if cork.velocity.Magnitude < 2 then
				cork.velocity = Vector3.zero
			end
		end
	else
		cork.model:PivotTo((from + move) * CFrame.new():Lerp(cork.spin, dt))
	end
	return true
end

function Champagne.step(dt: number)
	local now = os.clock()
	for _, bottle in bottles do
		if now < bottle.sprayUntil then
			local strength = (1 - (now - bottle.sprayFrom) / (bottle.sprayUntil - bottle.sprayFrom)) ^ 1.3
				* bottle.share
			local detail = if bottle.mouth then detailAt(bottle.mouth.WorldPosition) else 1
			for name, emitter in bottle.layers do
				emitter.Rate = Config.Spray[name].rate * strength * detail
			end
			local hiss = bottle.hiss
			if hiss then
				hiss.Volume = Config.hissSound.volume * math.sqrt(strength)
			end
		elseif next(bottle.layers) then
			if now > bottle.sprayUntil + Config.Detail.linger then
				clearSpray(bottle)
			else
				for _, emitter in bottle.layers do
					emitter.Rate = 0
				end
				if bottle.hiss then
					bottle.hiss.Volume = 0
				end
			end
		end
		local shaking = bottle.model:GetAttribute("Shaking") == true
		if shaking and not bottle.slosh and bottle.mouth then
			bottle.slosh = makeSound(bottle.mouth, Config.shakeSound, true)
		elseif not shaking and bottle.slosh then
			(bottle.slosh :: Sound):Destroy()
			bottle.slosh = nil
		end
		if #bottle.extras > 0 and now > bottle.extrasUntil then
			clearExtras(bottle)
		end
	end
	for index = #corks, 1, -1 do
		if not stepCork(corks[index], dt) then
			table.remove(corks, index)
		end
	end
end

return Champagne

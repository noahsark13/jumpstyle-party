local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Drinking"))

local localPlayer = Players.LocalPlayer
local auras = {}
local fall = nil

local function sequence(colors: { Color3 }): ColorSequence
	return ColorSequence.new(colors[1], colors[#colors])
end

local function addParticles(parent: BasePart, info): ParticleEmitter
	local Sparks = Config.Sparks
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "DrinkParticles"
	emitter.Texture = Config.Textures[info.kind]
	emitter.Color = sequence(info.colors)
	emitter.Rate = info.rate
	local size = info.size * (if info.kind == "Sparkle" then Sparks.sparkleScale else 1)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.6),
		NumberSequenceKeypoint.new(0.4, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	local clear = if info.kind == "Smoke" then Sparks.smokeTransparency else Sparks.transparency
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, clear),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.LightEmission = Sparks.lightEmission
	emitter.LightInfluence = 0
	emitter.Brightness = if info.kind == "Sparkle" then Sparks.brightness else 1
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	emitter.Lifetime = NumberRange.new(Sparks.seconds * 0.6, Sparks.seconds)
	emitter.Speed = NumberRange.new(Sparks.speed * 0.4, Sparks.speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.yAxis * Sparks.rise
	emitter.Parent = parent
	return emitter
end

local function addLight(parent: BasePart, info): PointLight
	local light = Instance.new("PointLight")
	light.Name = "DrinkLight"
	light.Color = info.colors[1]
	light.Brightness = info.brightness
	light.Range = info.range
	light.Parent = parent
	return light
end

local function addTrail(root: BasePart, colors: { Color3 }, parts: { Instance })
	local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
	top.Position = Vector3.yAxis * Config.Trail.width / 2
	bottom.Position = -top.Position
	top.Parent, bottom.Parent = root, root
	local trail = Instance.new("Trail")
	trail.Name = "DrinkTrail"
	trail.Attachment0, trail.Attachment1 = top, bottom
	trail.Color = sequence(colors)
	trail.Lifetime = Config.Trail.seconds
	trail.Transparency = NumberSequence.new(Config.Trail.transparency, 1)
	trail.LightEmission = Config.Sparks.lightEmission
	trail.Parent = root
	table.move({ trail, top, bottom }, 1, 3, #parts + 1, parts)
end

local function addFall(root: BasePart, effect, parts: { Instance })
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local force = Instance.new("VectorForce")
	force.Attachment0 = attachment
	force.ApplyAtCenterOfMass = true
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.Force = Vector3.zero
	force.Parent = root
	fall = { root = root, force = force, share = 1 - effect.gravity }
	table.insert(parts, force)
	table.insert(parts, attachment)
end

local function clear(player: Player)
	local aura = auras[player]
	auras[player] = nil
	if aura then
		for _, part in aura.parts do
			part:Destroy()
		end
	end
	if player == localPlayer then
		fall = nil
	end
end

local function show(player: Player)
	clear(player)
	local effect = Config.Effects[player:GetAttribute("DrinkEffect")]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not effect or not root then
		return
	end
	local parts = {}
	local aura = { parts = parts, rainbow = nil }
	auras[player] = aura
	if effect.particles then
		local on = character:FindFirstChild(effect.particles.on) or root
		table.insert(parts, addParticles(on, effect.particles))
	end
	if effect.light then
		local light = addLight(root, effect.light)
		table.insert(parts, light)
		aura.rainbow = if effect.rainbow then light else nil
	end
	if effect.trail then
		addTrail(root, effect.trail, parts)
	end
	if player == localPlayer then
		if effect.vision then
			table.insert(
				parts,
				addLight(root, { colors = { effect.color }, brightness = effect.vision, range = Config.Vision.range })
			)
		end
		if effect.gravity then
			addFall(root, effect, parts)
		end
	end
end

local function watchCharacter(player: Player, character: Model)
	character:WaitForChild("HumanoidRootPart")
	if player.Character == character then
		show(player)
	end
end

local function watch(player: Player)
	player:GetAttributeChangedSignal("DrinkEffect"):Connect(function()
		show(player)
	end)
	player.CharacterAdded:Connect(function(character)
		watchCharacter(player, character)
	end)
	if player.Character then
		watchCharacter(player, player.Character)
	end
end

Players.PlayerAdded:Connect(watch)
Players.PlayerRemoving:Connect(clear)
for _, player in Players:GetPlayers() do
	task.spawn(watch, player)
end

RunService.PreSimulation:Connect(function()
	if fall then
		local falling = fall.root.AssemblyLinearVelocity.Y < 0
			and fall.root.Parent.Humanoid.FloorMaterial == Enum.Material.Air
		fall.force.Force = if falling
			then Vector3.yAxis * fall.root.AssemblyMass * Workspace.Gravity * fall.share
			else Vector3.zero
	end
end)

RunService.RenderStepped:Connect(function()
	local hue = os.clock() / Config.Rainbow.secondsPerCycle % 1
	for _, aura in auras do
		if aura.rainbow then
			aura.rainbow.Color = Color3.fromHSV(hue, 1, 1)
		end
	end
end)

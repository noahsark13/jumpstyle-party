--!strict
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BeatClock = require(script.Parent.Parent:WaitForChild("Dancing"):WaitForChild("BeatClock"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("ChampagneGlow"))
local GlowState = require(script.Parent:WaitForChild("GlowState"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))

local View = Config.View
local Aura = Config.Aura
local TAU = math.pi * 2
local STILL = 0.002
local WHITE = Color3.new(1, 1, 1)
local AURA_NAME = "GlowAura"
local EDGES = { Top = 0, Right = 0.5, Bottom = 1, Left = 1.5 }

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("ChampagneGlow") :: ScreenGui
local bloom = Lighting:WaitForChild("GlowBloom") :: BloomEffect
local grade = Lighting:WaitForChild("GlowGrade") :: ColorCorrectionEffect
local parts = ReplicatedStorage:WaitForChild("Barware"):WaitForChild("Parts")
local auraTemplate = parts:WaitForChild(AURA_NAME)
local motes = parts:WaitForChild("GlowMotes"):Clone() :: BasePart
local sparks = motes:WaitForChild("Sparks") :: ParticleEmitter
local bubbles = motes:WaitForChild("Bubbles") :: ParticleEmitter

local edges: { [Frame]: number } = {}
for name, phase in EDGES do
	edges[gui:WaitForChild(name) :: Frame] = phase
end

local level = 0
local surge = 0
local lastGlow = 0
local phase = 0
local colors = Config.Tiers.CorvellePrestige.colors
local sinceAuras = 0
local auras: { [Player]: Attachment } = {}

local function beatSwell(): number
	if not PlayerSettings.get("FlashingLights") then
		return 0
	end
	local bpm, beats = BeatClock.read()
	if not bpm then
		return 0
	end
	local rest = 1 - beats % 1
	return rest * rest
end

local function setActive(active: boolean)
	bloom.Enabled = active
	grade.Enabled = active
	gui.Enabled = active and not player:GetAttribute("CameraUp")
	motes.Parent = if active then Workspace else nil
end

local function paint(swell: number)
	local tint = GlowState.color(colors, phase)
	local rush = surge * level
	bloom.Intensity = View.bloom * level * (1 + View.beatSwell * swell) + View.surgeBloom * rush
	grade.TintColor = WHITE:Lerp(tint, View.tint * level)
	grade.Brightness = View.brightness * level + View.surgeBrightness * rush
	grade.Saturation = View.saturation * level
	grade.Contrast = View.contrast * level
	local clear = 1 - math.min(1, View.edge * rush)
	for edge, offset in edges do
		edge.BackgroundColor3 = GlowState.color(colors, phase + offset)
		edge.BackgroundTransparency = clear
	end
	local range = ColorSequence.new(tint:Lerp(WHITE, 0.3), GlowState.color(colors, phase + 1))
	sparks.Color = range
	bubbles.Color = range
	sparks.Rate = View.sparks * level * (1 + rush * 2)
	bubbles.Rate = View.bubbles * level
end

local function float(camera: Camera)
	if
		camera.CameraType == Enum.CameraType.Scriptable
		or GuiService.ReducedMotionEnabled
		or not PlayerSettings.get("CameraMovement")
	then
		return
	end
	local turn = os.clock() / View.floatSeconds * TAU
	camera.CFrame *= CFrame.new(0, View.floatStuds * level * math.sin(turn * 1.3), 0) * CFrame.Angles(
		0,
		0,
		math.rad(View.floatDegrees) * level * math.sin(turn)
	)
end

local function drawView(dt: number)
	local target, tier = GlowState.of(player)
	if tier then
		colors = tier.colors
	end
	level += (target - level) * (1 - math.exp(-dt * View.riseRate))
	surge = math.max(0, surge - dt / View.surgeSeconds)
	if target == 0 and level < STILL then
		if bloom.Enabled then
			level = 0
			lastGlow = 0
			setActive(false)
		end
		return
	end
	phase += dt / View.colorSeconds
	setActive(true)
	local camera = Workspace.CurrentCamera
	motes.CFrame = CFrame.new(camera.CFrame.Position)
	paint(beatSwell())
	float(camera)
end

local function clearAura(who: Player)
	local aura = auras[who]
	auras[who] = nil
	if aura then
		aura:Destroy()
	end
end

local function drawAura(who: Player)
	local strength, tier = GlowState.of(who)
	local character = who.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if strength < Aura.startsAt or not root then
		clearAura(who)
		return
	end
	local aura = auras[who]
	if not aura or aura.Parent ~= root then
		clearAura(who)
		aura = auraTemplate:Clone() :: Attachment
		aura.Parent = root
		auras[who] = aura
	end
	local color = GlowState.color(tier.colors, Workspace:GetServerTimeNow() / View.colorSeconds)
	local light = (aura :: any).Light :: PointLight
	light.Color = color
	light.Brightness = Aura.light * strength
	local emitter = (aura :: any).Sparks :: ParticleEmitter
	emitter.Color = ColorSequence.new(color)
	emitter.Rate = Aura.sparks * strength
end

player:GetAttributeChangedSignal("GlowUntil"):Connect(function()
	local glow = player:GetAttribute("Glow") :: number
	surge = math.min(1, surge + math.max(0, glow - lastGlow) * View.surgeGain)
	lastGlow = glow
end)

Players.PlayerRemoving:Connect(clearAura)

RunService:BindToRenderStep("ChampagneGlow", Enum.RenderPriority.Camera.Value + 3, function(dt)
	drawView(dt)
	sinceAuras += dt
	if sinceAuras >= Aura.checkSeconds then
		sinceAuras = 0
		for _, who in Players:GetPlayers() do
			drawAura(who)
		end
	end
end)

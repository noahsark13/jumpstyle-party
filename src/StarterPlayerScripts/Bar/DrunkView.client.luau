local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Drinking"))
local DrunkMeter = require(script.Parent:WaitForChild("DrunkMeter"))
local Glow = require(ReplicatedStorage.Config:WaitForChild("ChampagneGlow"))
local GlowState = require(script.Parent:WaitForChild("GlowState"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))
local View = Config.View
local Drunk = Config.Drunk

local TAU = math.pi * 2
local STILL = 0.001
local WHITE = Color3.new(1, 1, 1)

local player = Players.LocalPlayer
local blur = Lighting:WaitForChild("DrunkBlur")
local grade = Lighting:WaitForChild("DrunkGrade")
local meter = player:WaitForChild("PlayerGui"):WaitForChild("BarHud"):WaitForChild("DrunkMeter")
local meterHome = meter.Position
local baseFov = Workspace.CurrentCamera.FieldOfView

local strength = 0
local out = 0
local shownLevel = 0
local outAt = 0
local swaying = false

local function effectOf()
	local name = player:GetAttribute("DrinkEffect")
	return name and Config.Effects[name]
end

local function ease(current: number, target: number, rate: number, dt: number): number
	local eased = current + (target - current) * (1 - math.exp(-dt * rate))
	return if math.abs(target - eased) < STILL then target else eased
end

local function wave(now: number, seconds: number): number
	return math.sin(now / seconds * TAU)
end

local function drawView(dt: number)
	local level = player:GetAttribute("Drunk") or 0
	local effect = effectOf()
	local target = math.clamp((level - View.startsAt) / (Drunk.full - View.startsAt), 0, 1)
	if effect and effect.sway then
		target *= effect.sway
	end
	target *= 1 - Glow.SwaySoftening * (GlowState.of(player))
	strength = ease(strength, target, View.smoothing, dt)
	local isOut = player:GetAttribute("PassedOut") and os.clock() - outAt >= View.outDelay
	out = ease(out, if isOut then 1 else 0, View.outFade, dt)
	local camera = Workspace.CurrentCamera
	local active = strength > 0 or out > 0
	blur.Enabled = active
	grade.Enabled = active
	local now = os.clock()
	local scripted = camera.CameraType == Enum.CameraType.Scriptable or Headset.on()
	if not active or scripted then
		if swaying and not scripted then
			camera.FieldOfView = baseFov
		end
		swaying = false
		if not active then
			return
		end
	end
	local motion = strength
		* (
			if GuiService.ReducedMotionEnabled or not PlayerSettings.get("CameraMovement")
				then View.reducedMotion
				else 1
		)
	local yaw = math.rad(View.yawDegreesPerSecond) * motion * wave(now, View.yawSeconds) * dt
	local roll = math.rad(View.rollDegrees) * motion * wave(now, View.rollSeconds)
	if not scripted then
		swaying = true
		camera.CFrame *= CFrame.Angles(0, yaw, roll)
		camera.FieldOfView = baseFov + View.fovDegrees * motion * wave(now, View.fovSeconds)
	end
	local pulse = 0.5 + 0.5 * wave(now, View.blurSeconds)
	blur.Size = math.max(View.blur * strength * strength * pulse, View.outBlur * out)
	grade.Brightness = View.outBrightness * out
	grade.Saturation = View.saturation * strength
	grade.TintColor = WHITE:Lerp(View.warmth, strength)
end

local function placeMeter()
	local position = meterHome
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		local lift = View.meterTouchLift
		local screen = meter.Parent.AbsoluteSize
		local small = math.min(screen.X, screen.Y) <= lift.smallScreen
		position -= UDim2.fromOffset(0, if small then lift.small else lift.large)
	end
	meter.Position = position
end

local function isStill(): boolean
	return GuiService.ReducedMotionEnabled or not PlayerSettings.get("CameraMovement")
end

local function drawMeter(dt: number)
	shownLevel = ease(shownLevel, player:GetAttribute("Drunk") or 0, View.meterFollow, dt)
	DrunkMeter.draw(shownLevel, player:GetAttribute("PassedOut") == true, isStill(), dt)
end

player:GetAttributeChangedSignal("PassedOut"):Connect(function()
	outAt = os.clock()
end)

placeMeter()
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(placeMeter)
meter.Parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeMeter)

RunService:BindToRenderStep("DrunkView", Enum.RenderPriority.Camera.Value + 2, function(dt)
	drawView(dt)
	drawMeter(dt)
end)

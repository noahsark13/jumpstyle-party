local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Body = require(ReplicatedStorage.Config:WaitForChild("DrunkBody"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Drinking"))
local DrunkMeter = require(script.Parent:WaitForChild("DrunkMeter"))
local Glow = require(ReplicatedStorage.Config:WaitForChild("ChampagneGlow"))
local GlowState = require(script.Parent:WaitForChild("GlowState"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))
local View = Config.View
local isStill = PlayerSettings.isStill
local Drunk = Config.Drunk

local TURNS_AT = Body.Stumble.stages[1].at
local TAU = math.pi * 2
local STILL = 0.001
local WHITE = Color3.new(1, 1, 1)

local player = Players.LocalPlayer
local blur = Lighting:WaitForChild("DrunkBlur")
local bloom = Lighting:WaitForChild("DrunkBloom")
local grade = Lighting:WaitForChild("DrunkGrade")
local meter = player:WaitForChild("PlayerGui"):WaitForChild("BarHud"):WaitForChild("DrunkMeter")
local meterHome = meter.Position
local baseFov = Workspace.CurrentCamera.FieldOfView

local strength = 0
local turning = 0
local out = 0
local asleep = 0
local crash = 0
local crashAt = 0
local ache = 0
local wokeAt = 0
local shownLevel = 0
local outAt = 0
local swaying = false
local stumbledAt = -math.huge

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

local function lids(since: number): (number, number)
	local flutter = View.flutter
	local into = since - (Drunk.outSeconds - flutter.seconds)
	if into < 0 or isStill() then
		return 1, View.outFade
	end
	for _, blink in flutter.blinks do
		if into >= blink.from and into <= blink.to then
			local progress = (into - blink.from) / (blink.to - blink.from)
			return 1 - blink.open * math.sin(progress * math.pi) ^ 2, flutter.rate
		end
	end
	return 1, flutter.rate
end

local function throb(now: number): number
	if isStill() then
		return 0
	end
	local beat = (0.5 + 0.5 * wave(now, View.ache.throbSeconds)) ^ View.ache.sharpness
	return beat * (0.65 + 0.35 * wave(now, View.ache.driftSeconds))
end

local function stumbleBlur(): number
	local Jolt = View.stumbleBlur
	local since = os.clock() - stumbledAt
	if since >= Jolt.seconds or isStill() then
		return 0
	end
	local share = if since < Jolt.rise then since / Jolt.rise else (Jolt.seconds - since) / (Jolt.seconds - Jolt.rise)
	local amount = math.abs(player:GetAttribute("StumbleStrength") or 0) ^ Jolt.power
	return Jolt.size * share * share * (3 - 2 * share) * amount
end

local function acheTarget(): number
	if not player:GetAttribute("Down") or player:GetAttribute("PassedOut") then
		return 0
	end
	local share = math.clamp((os.clock() - wokeAt) / View.ache.fadeSeconds, 0, 1)
	return 1 + (View.ache.least - 1) * share
end

local function spin(motionScale: number): (number, number, number)
	local Spin = View.spin
	local turn = (os.clock() - crashAt) / Spin.seconds * TAU
	local amount = crash ^ Spin.power * motionScale
	local tilt = Spin.tiltDegrees * amount * math.sin(turn) + Spin.overDegrees * crash ^ Spin.overPower * motionScale
	return math.rad(tilt), math.rad(Spin.yawDegreesPerSecond) * amount * math.cos(turn), Spin.fovDegrees * amount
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
	turning = ease(turning, math.clamp((level - TURNS_AT) / (Drunk.full - TURNS_AT), 0, 1), View.smoothing, dt)
	local since = os.clock() - outAt
	local isOut = player:GetAttribute("PassedOut")
	local closed, lidRate = 0, View.outFade
	if isOut then
		closed, lidRate = lids(since)
	end
	out = ease(out, closed, lidRate, dt)
	asleep = ease(asleep, if isOut then 1 else 0, if isOut then View.outFade else View.wakeBlurRate, dt)
	if player:GetAttribute("Crashing") then
		crash = math.clamp((os.clock() - crashAt) / Body.Crash.seconds, 0, 1)
		out = View.crashDark * crash ^ View.crashDarkPower
	else
		crash = ease(crash, 0, View.crashRate, dt)
	end
	ache = ease(ache, acheTarget(), View.ache.rate, dt)
	local camera = Workspace.CurrentCamera
	local active = strength > 0 or out > 0 or asleep > 0 or crash > 0 or ache > 0
	blur.Enabled = active
	bloom.Enabled = active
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
	local pain = throb(now) * ache
	local motion = strength * (1 + View.crashSway * crash) * (if isStill() then 0 else 1)
	local yaw = math.rad(View.yawDegreesPerSecond) * motion * turning * wave(now, View.yawSeconds) * dt
	local roll = math.rad(View.rollDegrees) * motion * wave(now, View.rollSeconds)
	local fov = View.fovDegrees * motion * wave(now, View.fovSeconds) - View.ache.fovDegrees * pain
	if crash > 0 then
		local tilt, turnRate, widen = spin(if isStill() then 0 else 1)
		roll += tilt
		yaw += turnRate * dt
		fov += widen
	end
	if not scripted then
		swaying = true
		camera.CFrame *= CFrame.Angles(0, yaw, roll)
		camera.FieldOfView = baseFov + fov
	end
	local pulse = if isStill() then 1 else 0.5 + 0.5 * wave(now, View.blurSeconds)
	local haze = strength ^ View.blurPower * (1 - View.blurSwell * pulse)
	local sore = View.ache.blur * ache + View.ache.throbBlur * pain
	local hazy = View.blur * haze + stumbleBlur() + View.crashBlur * crash ^ View.crashBlurPower
	blur.Size = math.max(hazy, View.outBlur * asleep, sore)
	bloom.Intensity = View.bloom * strength ^ View.bloomPower + View.crashBloom * crash
	grade.Brightness = math.min(View.outBrightness * out, -View.ache.dim * pain)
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

local function drawMeter(dt: number)
	shownLevel = ease(shownLevel, player:GetAttribute("Drunk") or 0, View.meterFollow, dt)
	DrunkMeter.draw(shownLevel, player:GetAttribute("PassedOut") == true, isStill(), dt)
end

player:GetAttributeChangedSignal("Crashing"):Connect(function()
	if player:GetAttribute("Crashing") then
		crashAt = os.clock()
	end
end)

player:GetAttributeChangedSignal("Stumbles"):Connect(function()
	stumbledAt = os.clock()
end)

player:GetAttributeChangedSignal("PassedOut"):Connect(function()
	outAt = os.clock()
	wokeAt = outAt
end)

placeMeter()
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(placeMeter)
meter.Parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeMeter)

RunService:BindToRenderStep("DrunkView", Enum.RenderPriority.Camera.Value + 2, function(dt)
	drawView(dt)
	drawMeter(dt)
end)

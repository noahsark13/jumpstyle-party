local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Drinking"))
local Glow = require(ReplicatedStorage.Config:WaitForChild("ChampagneGlow"))
local GlowState = require(script.Parent:WaitForChild("GlowState"))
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
local lying = nil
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
	out = ease(out, if player:GetAttribute("PassedOut") then 1 else 0, View.outFade, dt)
	local camera = Workspace.CurrentCamera
	local active = strength > 0 or out > 0
	blur.Enabled = active
	grade.Enabled = active
	local now = os.clock()
	local scripted = camera.CameraType == Enum.CameraType.Scriptable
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

local function stageOf(level: number)
	local current = Drunk.stages[1]
	for _, stage in Drunk.stages do
		if level >= stage.at then
			current = stage
		end
	end
	return current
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
	local level = player:GetAttribute("Drunk") or 0
	local passedOut = player:GetAttribute("PassedOut") == true
	local effect = effectOf()
	shownLevel = ease(shownLevel, level, View.meterFollow, dt)
	local stage = stageOf(shownLevel)
	local color = if passedOut then Drunk.outColor else stage.color
	meter.Level.Stage.Text = if passedOut then Drunk.outName else stage.name
	meter.Level.Stage.TextColor3 = color
	meter.Level.Bar.Fill.BackgroundColor3 = color
	meter.Level.Bar.Fill.Size = UDim2.fromScale(math.clamp(shownLevel / Drunk.full, 0, 1), 1)
	local _, tier, glowLeft = GlowState.of(player)
	if tier then
		effect = { name = Glow.Name, color = tier.colors[1], blurb = tier.blurb }
	end
	meter.Effect.Visible = effect ~= nil
	if effect then
		local left = if tier
			then glowLeft
			else math.max(0, (player:GetAttribute("DrinkEffectUntil") or 0) - Workspace:GetServerTimeNow())
		meter.Effect.Title.Text = effect.name
		meter.Effect.Title.TextColor3 = effect.color
		meter.Effect.Time.Text = string.format("%d:%02d", left // 60, left % 60)
		meter.Effect.Blurb.Text = effect.blurb
	end
end

local function standUp()
	if lying then
		for _, part in lying do
			part:Destroy()
		end
		lying = nil
	end
end

local function lieDown(root: BasePart)
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.CFrame = root.CFrame.Rotation * CFrame.Angles(math.pi / 2, 0, 0)
	align.MaxTorque = math.huge
	align.Responsiveness = View.fallResponsiveness
	align.Parent = root
	lying = { align, attachment }
end

player:GetAttributeChangedSignal("PassedOut"):Connect(function()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	standUp()
	if not root or humanoid.Sit then
		return
	elseif player:GetAttribute("PassedOut") then
		lieDown(root)
	else
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end)

placeMeter()
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(placeMeter)
meter.Parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeMeter)

RunService:BindToRenderStep("DrunkView", Enum.RenderPriority.Camera.Value + 2, function(dt)
	drawView(dt)
	drawMeter(dt)
end)

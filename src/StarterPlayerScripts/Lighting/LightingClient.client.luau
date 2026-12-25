local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BoothEqualizer = require(script.Parent:WaitForChild("BoothEqualizer"))
local FloorLift = require(script.Parent:WaitForChild("FloorLift"))
local LightingConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lighting"))
local LightingTypes = require(ReplicatedStorage:WaitForChild("Lighting"):WaitForChild("LightingTypes"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))
local StageView = require(script.Parent:WaitForChild("StageView"))
local BeamConfig = LightingConfig.Beam
local SteadyConfig = LightingConfig.Steady
local StageConfig = LightingConfig.StageView
local HazeConfig = LightingConfig.Haze
local SmokeConfig = LightingConfig.Smoke
local FadeConfig = LightingConfig.Fade
local FlashConfig = LightingConfig.Flash
local FixtureConfig = LightingConfig.Fixture
local BlinderConfig = LightingConfig.Blinder
local SequenceConfig = LightingConfig.Sequence
local ParticleConfig = LightingConfig.Particles
local lightingEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_Lighting")

local state = {
	controls = LightingTypes.defaultControls(),
	bpm = 120,
	beatAnchor = Workspace:GetServerTimeNow(),
	colorAnchor = Workspace:GetServerTimeNow(),
	colorPeriod = 2,
}

local fireConfetti
local applyEmitterToggles
local confettiTintStale = true

lightingEvent.OnClientEvent:Connect(function(packet)
	if type(packet) ~= "table" then
		return
	end

	if packet.kind == "confetti" then
		if fireConfetti then
			fireConfetti()
		end
		return
	end

	if packet.kind ~= "state" then
		return
	end

	if packet.controls then
		state.controls = packet.controls
	end
	if packet.bpm then
		state.bpm = packet.bpm
	end
	if packet.beatAnchor then
		state.beatAnchor = packet.beatAnchor
	end
	if packet.colorAnchor ~= nil then
		state.colorAnchor = packet.colorAnchor
	end
	if packet.colorPeriod ~= nil and packet.colorPeriod > 0 then
		state.colorPeriod = packet.colorPeriod
	end

	if applyEmitterToggles then
		applyEmitterToggles()
	end
end)

local fixtures = {}
local beamShapes = {}
local homePoses = {}
local flashPoses = {}

local function homeOf(part)
	local home = homePoses[part]
	if not home then
		home = part.CFrame
		homePoses[part] = home
	end
	return home
end

local moverCounts = { [false] = 0, [true] = 0 }

local CONFETTI_BURST = 130

fireConfetti = function()
	for _, fixture in ipairs(fixtures) do
		if fixture.type == LightingTypes.FixtureType.Confetti and fixture.emitters then
			local share = math.max(1, math.floor(CONFETTI_BURST / #fixture.emitters + 0.5))
			for _, emitter in fixture.emitters do
				emitter:Emit(share)
			end
		end
	end
end

applyEmitterToggles = function()
	local controls = state.controls

	for _, fixture in ipairs(fixtures) do
		if fixture.type == LightingTypes.FixtureType.Smoke and fixture.emitters then
			local spraying = controls.smoke == true
			for _, emitter in fixture.emitters do
				emitter.Enabled = spraying
			end
		elseif fixture.type == LightingTypes.FixtureType.Bubbles and fixture.emitter then
			fixture.emitter.Enabled = controls.bubbles == true
		end
	end
end

local function findLight(model)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("Light") then
			return descendant
		end
	end
	return nil
end

local function findEmitter(model)
	local emitter = model:FindFirstChild("Emitter", true)
	if emitter then
		return emitter
	end
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("ParticleEmitter") then
			return descendant
		end
	end
	return nil
end

local function findEmitters(model)
	local emitters = {}
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("ParticleEmitter") then
			table.insert(emitters, descendant)
		end
	end
	return emitters
end

local function findFloorDiagonals(model)
	local diagonals = {}
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			local col = descendant:GetAttribute("Col")
			local row = descendant:GetAttribute("Row")
			if type(col) == "number" and type(row) == "number" then
				local diagonal = diagonals[col + row]
				if not diagonal then
					diagonal = { parts = {} }
					diagonals[col + row] = diagonal
				end
				table.insert(diagonal.parts, descendant)
			end
		end
	end
	return diagonals
end

local function findScreenParts(fixture, model)
	local gui = model:FindFirstChildWhichIsA("SurfaceGui", true)
	if not gui then
		return
	end
	fixture.gui = gui
	fixture.gradient = gui:FindFirstChildWhichIsA("UIGradient", true)
	local waves = {}
	for _, descendant in ipairs(gui:GetDescendants()) do
		if descendant:IsA("ImageLabel") and descendant:GetAttribute("WaveSlot") then
			table.insert(waves, descendant)
		end
	end
	table.sort(waves, function(a, b)
		return a:GetAttribute("WaveSlot") < b:GetAttribute("WaveSlot")
	end)
	fixture.waves = waves
end

local DEFAULT_LASER_LENGTH = 40

local function buildLaserBeams(carrier)
	local beamsFolder = carrier:FindFirstChild("Beams")
	if not beamsFolder then
		return nil, DEFAULT_LASER_LENGTH, CFrame.identity
	end

	local beams = {}
	for _, beam in ipairs(beamsFolder:GetChildren()) do
		if beam:IsA("Beam") then
			local index = tonumber(string.match(beam.Name, "_(%d+)$"))
			local endAttachment = index and carrier:FindFirstChild("End_" .. index)
			if endAttachment then
				table.insert(beams, {
					beam = beam,
					endA = endAttachment,
					index = index,

					randomYaw = 0,
					randomPitch = 0,
					randomYawTarget = 0,
					randomPitchTarget = 0,
					randomTimer = math.random() * 1.5,
				})
			end
		end
	end

	local length = DEFAULT_LASER_LENGTH
	local frame = CFrame.identity
	local emitter = carrier:FindFirstChild("Emitter")
	if emitter and emitter:IsA("Attachment") then
		frame = emitter.CFrame
		if beams[1] then
			length = (beams[1].endA.Position - emitter.Position).Magnitude
		end
	end

	return beams, length, frame
end

local function findFlashParts(fixture, model)
	local origin = model:FindFirstChild("Origin", true)
	local target = model:FindFirstChild("Target", true)
	if not (origin and target and origin:IsA("Attachment") and target:IsA("Attachment")) then
		return
	end

	local pose = flashPoses[origin]
	if not pose then
		local offset = target.WorldPosition - origin.WorldPosition
		pose = { home = origin.WorldPosition, direction = offset.Unit, length = offset.Magnitude }
		flashPoses[origin] = pose
	end
	fixture.flashOrigin = origin
	fixture.flashTarget = target
	fixture.flashHome = pose.home
	fixture.flashDirection = pose.direction
	fixture.flashLength = pose.length
	if fixture.beam then
		fixture.beam.Brightness = FlashConfig.BeamBrightness
	end
	fixture.flashIndex = model:GetAttribute("Index")
end

type FadePoint = { time: number, level: number }

local function beamFalloff(width0: number, width1: number): { FadePoint }
	local widening = width1 / width0
	local points = {}
	for step = 0, BeamConfig.Segments do
		local time = step / BeamConfig.Segments
		local stretched = time * widening / (1 - time + time * widening)
		local taper = (1 - BeamConfig.TextureFalloff * stretched) / (1 - BeamConfig.TextureFalloff * time)
		local ending = math.clamp((1 - time) / (1 - BeamConfig.EndFadeStart), 0, 1)
		points[step + 1] = { time = time, level = taper * ending }
	end
	return points
end

local function beamFade(falloff: { FadePoint }, alpha: number): NumberSequence
	local keypoints = table.create(#falloff)
	for index, point in falloff do
		keypoints[index] = NumberSequenceKeypoint.new(point.time, 1 - alpha * point.level)
	end
	return NumberSequence.new(keypoints)
end

local function captureBeamShape(fixture, shapes)
	local beam = fixture.beam
	if not (beam and beam:IsA("Beam")) then
		return
	end
	local light = fixture.light
	local shape = beamShapes[beam]
		or {
			width0 = beam.Width0,
			width1 = beam.Width1,
			lightAngle = if light and light:IsA("SpotLight") then light.Angle else nil,
		}
	shapes[beam] = shape
	fixture.beamShape = shape
end

local function placeInSequence(rig)
	local stageEnd = rig:GetAttribute("StageEnd")
	local backEnd = rig:GetAttribute("BackEnd")
	if not (stageEnd and backEnd) then
		return
	end

	local span = backEnd - stageEnd
	local axis = span.Unit
	local across = axis:Cross(Vector3.yAxis)
	local widest = {}
	for _, fixture in fixtures do
		if fixture.group ~= "" and not fixture.standalone then
			local offset = fixture.model:GetBoundingBox().Position - stageEnd
			local lateral = offset:Dot(across)
			fixture.station =
				math.round(math.clamp(offset:Dot(axis) / span.Magnitude, 0, 1) * (SequenceConfig.Stations - 1))
			fixture.side = math.round(math.sign(lateral))
			fixture.lateral = math.abs(lateral)
			widest[fixture.group] = math.max(widest[fixture.group] or 1, fixture.lateral)
		end
	end
	for _, fixture in fixtures do
		if fixture.lateral then
			fixture.lateral /= widest[fixture.group]
		end
	end
end

local function gatherFixtures()
	fixtures = {}
	local shapes = {}

	local rig = Workspace:FindFirstChild("LightingRig")
	if not rig then
		beamShapes = shapes
		return
	end

	local moverSlots = { [false] = 0, [true] = 0 }
	local colorSlots = { [false] = 0, [true] = 0 }
	local groupCounts = {}

	for _, model in ipairs(rig:GetDescendants()) do
		if model:IsA("Model") then
			local fixtureType = model:GetAttribute("FixtureType")
			if fixtureType then
				local yoke = model:FindFirstChild("Yoke", true)
				local standalone = LightingTypes.attr(model, "Standalone")

				local fixture = {
					type = fixtureType,
					model = model,
					body = model:FindFirstChild("Body"),
					yoke = yoke,
					beam = model:FindFirstChild("Beam", true),
					lens = model:FindFirstChild("Lens", true),
					light = findLight(model),

					reactive = LightingTypes.attr(model, "Reactive"),
					movable = LightingTypes.attr(model, "Movable"),
					group = LightingTypes.attr(model, "Group"),
					groupDefault = LightingTypes.attr(model, "GroupActive"),
					moveScale = LightingTypes.attr(model, "MoveScale"),
					standalone = standalone,
					colorSlot = colorSlots[standalone],

					moveAmount = 0,
				}

				if fixture.beam and fixture.beam:IsA("Beam") then
					fixture.beam.Segments = BeamConfig.Segments
					fixture.beamFalloff = if beamShapes[fixture.beam]
						then beamFalloff(beamShapes[fixture.beam].width0, beamShapes[fixture.beam].width1)
						else beamFalloff(fixture.beam.Width0, fixture.beam.Width1)
				end

				colorSlots[standalone] += 1

				local side = model:GetAttribute("Side")
				if type(side) ~= "number" then
					side = groupCounts[fixture.group] or 0
					groupCounts[fixture.group] = side + 1
				end
				fixture.flashSide = side

				if yoke then
					fixture.yokeHome = homeOf(yoke)
				end

				local head = model:FindFirstChild("Head", true)
				if yoke and head and head:IsA("BasePart") then
					fixture.head = head
					fixture.headOffset = homeOf(yoke):ToObjectSpace(homeOf(head))
					fixture.flare = model:FindFirstChild("Flare", true)
					if fixture.lens then
						fixture.lensOffset = homeOf(head):ToObjectSpace(homeOf(fixture.lens))
						fixture.moveParts = { yoke, head, fixture.lens }
					else
						fixture.moveParts = { yoke, head }
					end
					fixture.moveTargets = {}
					local tiltAxis = head:FindFirstChild("TiltAxis")
					fixture.tiltPivot = if tiltAxis and tiltAxis:IsA("Attachment")
						then tiltAxis.CFrame
						else CFrame.identity
				end

				if
					fixtureType == LightingTypes.FixtureType.Spotlight
					or fixtureType == LightingTypes.FixtureType.Beam
				then
					captureBeamShape(fixture, shapes)
				end

				fixture.aimScale = model:GetAttribute("AimScale") or 1
				fixture.lightScale = model:GetAttribute("LightScale") or 1

				if LightingTypes.Moving[fixtureType] == true then
					fixture.moverSlot = moverSlots[standalone]
					moverSlots[standalone] += 1
				end

				if fixtureType == LightingTypes.FixtureType.Bubbles then
					fixture.emitter = findEmitter(model)
				elseif
					fixtureType == LightingTypes.FixtureType.Smoke
					or fixtureType == LightingTypes.FixtureType.Confetti
				then
					fixture.emitters = findEmitters(model)
				end

				if fixtureType == LightingTypes.FixtureType.Laser and yoke then
					local carrier = if fixture.head and fixture.head:FindFirstChild("Beams") then fixture.head else yoke
					fixture.laserBeams, fixture.laserLength, fixture.laserFrame = buildLaserBeams(carrier)
				end

				if fixtureType == LightingTypes.FixtureType.Flash then
					findFlashParts(fixture, model)
				elseif fixtureType == LightingTypes.FixtureType.Floor then
					fixture.diagonals = findFloorDiagonals(model)
					fixture.lift = if standalone then nil else FloorLift.bind(model)
					fixture.offLevel = model:GetAttribute("OffLevel") or LightingConfig.Floor.OffLevel
					fixture.neutralTint = model:GetAttribute("NeutralTint")
					fixture.pulseCurve = model:GetAttribute("PulseCurve") or 1
				elseif fixtureType == LightingTypes.FixtureType.Screen then
					findScreenParts(fixture, model)
				elseif fixtureType == LightingTypes.FixtureType.Equalizer then
					BoothEqualizer.bind(fixture, model)
				elseif fixtureType == LightingTypes.FixtureType.Blinder then
					fixture.column = model:GetAttribute("Column")
					if fixture.column then
						fixture.flashSide = fixture.column
					end
				end

				if
					fixtureType == LightingTypes.FixtureType.Floor
					or fixtureType == LightingTypes.FixtureType.Blinder
				then
					local bounds, size = model:GetBoundingBox()
					fixture.center = bounds.Position
					fixture.radius = size.Magnitude / 2
					fixture.sinceDraw = 0
				end

				table.insert(fixtures, fixture)
			end
		end
	end

	placeInSequence(rig)
	confettiTintStale = true

	beamShapes = shapes
	moverCounts = moverSlots
end

local REGATHER_DEBOUNCE = 0.15
local rebuildPending = false

local function scheduleGather()
	if rebuildPending then
		return
	end
	rebuildPending = true

	task.delay(REGATHER_DEBOUNCE, function()
		rebuildPending = false
		gatherFixtures()
		applyEmitterToggles()
	end)
end

local function forgetHome(descendant)
	homePoses[descendant] = nil
	flashPoses[descendant] = nil
	scheduleGather()
end

local function watchRig()
	gatherFixtures()
	applyEmitterToggles()

	local rig = Workspace:FindFirstChild("LightingRig")
	if rig then
		rig.DescendantAdded:Connect(scheduleGather)
		rig.DescendantRemoving:Connect(forgetHome)
	end
end

Workspace.ChildAdded:Connect(function(child)
	if child.Name == "LightingRig" then
		task.wait(0.1)
		watchRig()
	end
end)

watchRig()

local function lerpColor(a, b, t)
	return Color3.new(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end

local function beatPosition()
	local now = Workspace:GetServerTimeNow()
	local beatsPerSecond = state.bpm / 60
	return (now - state.beatAnchor) * beatsPerSecond
end

local function colorPhase()
	return (Workspace:GetServerTimeNow() - state.colorAnchor) / state.colorPeriod
end

local function gradientColor(palette, phase, offset)
	local colors = palette.colors
	local count = #colors
	if count == 0 then
		return Color3.new(1, 1, 1)
	end
	if count == 1 then
		return colors[1]
	end

	local p = phase + offset
	local base = math.floor(p)
	local frac = p - base

	frac = frac * frac * (3 - 2 * frac)

	local fromIndex = (base % count) + 1
	local toIndex = (base % count + 1) % count + 1
	return lerpColor(colors[fromIndex], colors[toIndex], frac)
end

local movePhase = 0

local UNISON_TIME = 0.9
local unisonAmount = 0
local unisonRaw = 0

local laserSpreadCurrent = LightingTypes.defaultLaser().spread
local beamSpreadCurrent = LightingTypes.defaultControls().beamSpread

local PATTERN_BLEND_TIME = 0.5
local laserPatternBlend = 0

local RANDOM_BLEND_TIME = 0.6
local RANDOM_REROLL_MIN = 0.5
local RANDOM_REROLL_MAX = 1.6
local RANDOM_EASE_RATE = 2.2
local RANDOM_YAW_RANGE = 1.4
local RANDOM_PITCH_RANGE = 1.0
local RANDOM_SPREAD_REFERENCE = 1.2
local laserRandomBlend = 0

local function smoothstep(t)
	return t * t * (3 - 2 * t)
end

local function approach(current, target, ratePerSecond, dt)
	if current < target then
		return math.min(target, current + dt * ratePerSecond)
	elseif current > target then
		return math.max(target, current - dt * ratePerSecond)
	end
	return current
end

local MAX_PALETTE_LAYERS = 4
local paletteLayers = { { palette = LightingTypes.Palettes[state.controls.paletteIndex], alpha = 1 } }

local function stepPalette(palette, dt)
	if paletteLayers[#paletteLayers].palette ~= palette then
		if #paletteLayers >= MAX_PALETTE_LAYERS then
			table.remove(paletteLayers, 1)
		end
		table.insert(paletteLayers, { palette = palette, alpha = 0 })
	end
	for index = 2, #paletteLayers do
		local layer = paletteLayers[index]
		layer.alpha = math.min(1, layer.alpha + dt / FadeConfig.PaletteSeconds)
	end
	while #paletteLayers > 1 and paletteLayers[2].alpha >= 1 do
		table.remove(paletteLayers, 1)
		confettiTintStale = true
	end
end

local function paletteColor(phase, offset)
	local color = gradientColor(paletteLayers[1].palette, phase, offset)
	for index = 2, #paletteLayers do
		local layer = paletteLayers[index]
		color = lerpColor(color, gradientColor(layer.palette, phase, offset), smoothstep(layer.alpha))
	end
	return color
end

local WHITE = Color3.new(1, 1, 1)
local Handlers = {}

local viewFrame = CFrame.identity
local viewSin, viewCos = 0, 1

local function readView()
	local camera = Workspace.CurrentCamera
	local size = camera.ViewportSize
	local halfHeight = math.tan(math.rad(camera.FieldOfView) / 2)
	local halfAngle = math.atan(halfHeight * math.sqrt(1 + (size.X / math.max(size.Y, 1)) ^ 2))
	viewFrame = camera.CFrame
	viewSin, viewCos = math.sin(halfAngle), math.cos(halfAngle)
end

local function inView(fixture)
	local seen = viewFrame:PointToObjectSpace(fixture.center)
	local aside = math.sqrt(seen.X * seen.X + seen.Y * seen.Y)
	return aside * viewCos + seen.Z * viewSin <= fixture.radius
end

local function tintParticles(phase)
	local tintConfetti = confettiTintStale or #paletteLayers > 1
	confettiTintStale = false
	for _, fixture in fixtures do
		if fixture.type == LightingTypes.FixtureType.Bubbles and fixture.emitter then
			fixture.emitter.Color = ColorSequence.new(
				WHITE:Lerp(paletteColor(phase, 0), ParticleConfig.BubbleTint),
				WHITE:Lerp(paletteColor(phase, ParticleConfig.BubbleColorSteps), ParticleConfig.BubbleTint)
			)
		elseif tintConfetti and fixture.type == LightingTypes.FixtureType.Confetti and fixture.emitters then
			for index, emitter in fixture.emitters do
				emitter.Color = ColorSequence.new(WHITE:Lerp(paletteColor(0, index - 1), ParticleConfig.ConfettiTint))
			end
		end
	end
end

local PAN_RANGE_RAD = math.rad(120)
local TILT_RANGE_RAD = math.rad(75)

local LENS_OFF_COLOR = Color3.fromRGB(18, 18, 22)

local function aimYoke(fixture, panRadians, tiltRadians)
	if not (fixture.yoke and fixture.yokeHome) then
		return
	end
	if fixture.head then
		local yokeCFrame = fixture.yokeHome * CFrame.Angles(0, panRadians, 0)
		local pivot = fixture.tiltPivot
		local headCFrame = yokeCFrame * fixture.headOffset * pivot * CFrame.Angles(tiltRadians, 0, 0) * pivot:Inverse()
		local targets = fixture.moveTargets
		targets[1] = yokeCFrame
		targets[2] = headCFrame
		if fixture.lensOffset then
			targets[3] = headCFrame * fixture.lensOffset
		end
		Workspace:BulkMoveTo(fixture.moveParts, targets, Enum.BulkMoveMode.FireCFrameChanged)
		return
	end
	fixture.yoke.CFrame = fixture.yokeHome * CFrame.Angles(0, panRadians, 0) * CFrame.Angles(tiltRadians, 0, 0)
end

local function tintLens(fixture, color, lit)
	if fixture.lens then
		fixture.lens.Color = LENS_OFF_COLOR:Lerp(color, lit)
	end
end

local function shapeBeam(fixture, spread)
	local shape = fixture.beamShape
	if not shape then
		return
	end
	local key = math.floor(spread * 200 + 0.5)
	if fixture._beamSpreadKey == key then
		return
	end
	fixture._beamSpreadKey = key
	fixture.beam.Width1 = shape.width0 + (shape.width1 - shape.width0) * spread
	if shape.lightAngle and fixture.light then
		fixture.light.Angle = math.max(BeamConfig.MinLightAngle, shape.lightAngle * spread)
	end
end

local function hazeBrightness(haze)
	return 1 + math.max(0, haze - 1) * HazeConfig.BrightBoost
end

local function renderMovingHead(fixture, params)
	aimYoke(fixture, params.panA * PAN_RANGE_RAD * fixture.aimScale, params.tiltA * TILT_RANGE_RAD * fixture.aimScale)
	shapeBeam(fixture, params.beamSpread)

	if fixture.beam then
		fixture.beam.Color = ColorSequence.new(params.col)

		local lit = math.clamp(params.inten, 0, 1)
		local base = if params.strobeActive then HazeConfig.StrobeAlpha else HazeConfig.BeamAlpha
		local shown = if params.strobeActive or params.outputOff
			then lit
			else (FixtureConfig.BeamFloor + (1 - FixtureConfig.BeamFloor) * lit) * params.fade
		local alpha = math.clamp(shown * base * params.haze, 0, 1)
		local key = math.floor(alpha * 128)
		if fixture._beamTransparencyKey ~= key then
			fixture._beamTransparencyKey = key
			fixture.beam.Transparency = beamFade(fixture.beamFalloff, if key == 0 then 0 else alpha)
		end

		local hazeKey = math.floor(params.haze * 100)
		if fixture._beamHazeKey ~= hazeKey then
			fixture._beamHazeKey = hazeKey
			fixture.beam.Brightness = hazeBrightness(params.haze)
		end
	end

	local lit = math.clamp(params.inten, 0, 1)
	if fixture.head then
		tintLens(fixture, params.col, lit)
	end
	if fixture.flare then
		fixture.flare.ImageColor3 = params.col
		fixture.flare.ImageTransparency = 1 - lit * FixtureConfig.FlareAlpha
	end

	if fixture.light then
		fixture.light.Color = params.col
		fixture.light.Brightness = params.inten
			* fixture.lightScale
			* params.lightBoost
			* (if params.strobeActive then FixtureConfig.MoverStrobeBrightness else FixtureConfig.MoverBrightness)
	end
end

Handlers[LightingTypes.FixtureType.Spotlight] = renderMovingHead
Handlers[LightingTypes.FixtureType.Beam] = renderMovingHead

Handlers[LightingTypes.FixtureType.Wash] = function(fixture, params)
	if fixture.lens then
		fixture.lens.Color = params.col
		fixture.lens.Transparency = 1
			- math.clamp(params.inten, 0, 1) * (if params.strobeActive then 1 else FixtureConfig.WashLensAlpha)
	end
	if fixture.light then
		fixture.light.Color = params.col
		fixture.light.Brightness = params.inten
			* params.lightBoost
			* (if params.strobeActive then FixtureConfig.WashStrobeBrightness else FixtureConfig.WashBrightness)
	end
end

Handlers[LightingTypes.FixtureType.Blinder] = function(fixture, params)
	if not (fixture.lens and fixture.column) or not (fixture.light or inView(fixture)) then
		return
	end

	local level = 0
	if not params.outputOff then
		local lit = math.clamp(params.inten, 0, 1)
		if params.strobeActive then
			level = lit
		else
			local wave = 0.5
				+ 0.5
					* math.sin(
						(params.beats / BlinderConfig.WaveBeats - fixture.column * BlinderConfig.WaveStep) * 2 * math.pi
					)
			level = (BlinderConfig.IdleLevel + (BlinderConfig.PulseLevel - BlinderConfig.IdleLevel) * lit * wave)
				* params.fade
		end
		level = math.min(level * (1 + StageConfig.PanelBoost * params.stageView), 1)
	end

	local color = paletteColor(params.colorPhase, fixture.column * BlinderConfig.ColorStep)
	fixture.lens.Color = LENS_OFF_COLOR:Lerp(color, level)
	if fixture.light then
		fixture.light.Color = color
		fixture.light.Brightness = level * BlinderConfig.LightBrightness
	end
end

local FloorConfig = LightingConfig.Floor
local ScreenConfig = LightingConfig.Screen
local FLOOR_DARK = Color3.fromRGB(6, 6, 10)
Handlers[LightingTypes.FixtureType.Flash] = function(fixture, params)
	if not fixture.flashOrigin then
		return
	end

	local level = params.flashLevel

	local key = math.floor(level * 64)
	if key == 0 then
		if fixture._flashKey == 0 then
			return
		end
		level = 0
	end
	fixture._flashKey = key

	local yaw = math.rad(FlashConfig.SweepDegrees)
		* math.sin(params.beats / FlashConfig.SweepBeats * 2 * math.pi + fixture.flashIndex * FlashConfig.IndexPhase)
	local color = params.col

	if fixture.head then
		aimYoke(fixture, yaw, 0)
		tintLens(fixture, color, level)
		if fixture.flare then
			fixture.flare.ImageColor3 = color
			fixture.flare.ImageTransparency = 1 - level * FixtureConfig.FlareAlpha
		end
	else
		local direction = CFrame.Angles(0, yaw, 0) * fixture.flashDirection
		fixture.flashOrigin.WorldCFrame = CFrame.lookAt(fixture.flashHome, fixture.flashHome + direction)
		fixture.flashTarget.WorldPosition = fixture.flashHome + direction * fixture.flashLength
		if fixture.lens then
			fixture.lens.Color = color
			fixture.lens.Transparency = 1 - level
		end
	end

	if fixture.beam then
		fixture.beam.Color = ColorSequence.new(color)
		fixture.beam.Transparency = beamFade(fixture.beamFalloff, level * FlashConfig.Alpha)
	end
	if fixture.light then
		fixture.light.Color = color
		fixture.light.Brightness = level * FlashConfig.LightBrightness
	end
end

local function floorColor(fixture, color)
	if not fixture.neutralTint then
		return color
	end
	local _, saturation = color:ToHSV()
	return fixture.neutralTint:Lerp(color, saturation)
end

Handlers[LightingTypes.FixtureType.Floor] = function(fixture, params)
	if not fixture.diagonals then
		return
	end
	local inten = math.max(params.inten, 0) ^ fixture.pulseCurve
	if fixture.light then
		fixture.light.Color = floorColor(fixture, paletteColor(params.colorPhase, 0))
		fixture.light.Brightness = if params.outputOff then 0 else inten * FloorConfig.GlowBrightness
	end
	fixture.sinceDraw += params.dt
	if not inView(fixture) then
		return
	end
	if fixture.lift then
		FloorLift.update(fixture.lift, params.beats, if params.outputOff then 0 else params.fade, params.dt)
	end
	if fixture.sinceDraw < FloorConfig.DrawInterval and not params.strobing then
		return
	end
	fixture.sinceDraw = 0

	local beatIndex = if params.steady then 0 else math.floor(params.beats)
	local brightest = fixture.lightScale * (if fixture.standalone then 1 else FloorConfig.MainLevel)
	for index, diagonal in fixture.diagonals do
		local level = 0
		if not params.outputOff then
			local on = (index + beatIndex) % 2 == 0
			level = inten * brightest * (if on then 1 else fixture.offLevel)
		end
		local color = floorColor(fixture, paletteColor(params.colorPhase, index * FloorConfig.ColorStep))
		local shown = FLOOR_DARK:Lerp(color, math.clamp(level, 0, 1))
		if diagonal.shown ~= shown then
			diagonal.shown = shown
			for _, part in diagonal.parts do
				part.Color = shown
			end
		end
	end
end

Handlers[LightingTypes.FixtureType.Screen] = function(fixture, params)
	if not fixture.gui then
		return
	end
	local phase = params.colorPhase
	if fixture.gradient then
		local spread = ScreenConfig.GradientSpread
		fixture.gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, paletteColor(phase, 0)),
			ColorSequenceKeypoint.new(0.5, paletteColor(phase, spread)),
			ColorSequenceKeypoint.new(1, paletteColor(phase, spread * 2)),
		})
	end
	local scroll = (params.beats / ScreenConfig.ScrollBeats) % 1
	for slot, wave in fixture.waves do
		wave.Position = UDim2.fromScale(slot - 1 - scroll, 0)
		wave.ImageColor3 = params.col
	end
	fixture.gui.Brightness = if params.outputOff
		then 0
		else (ScreenConfig.BaseBrightness + ScreenConfig.PulseBrightness * math.clamp(params.inten, 0, 1)) * params.fade
end

Handlers[LightingTypes.FixtureType.Equalizer] = function(fixture, params)
	BoothEqualizer.render(fixture, params, paletteColor)
end

local LaserPatterns = LightingTypes.LaserPatterns
local LASER_GLOW_WIDTH = 3
local function laserEndPosition(yaw, pitch, length)
	return CFrame.Angles(0, 0, yaw) * CFrame.Angles(pitch, 0, 0) * Vector3.new(0, -length, 0)
end

local function laserTransparency(params)
	if params.outputOff then
		return 1
	end
	local lit = math.clamp(params.inten, 0, 1)
	local alpha = if params.strobeActive
		then lit
		else (HazeConfig.LaserAlpha - (1 - lit) * HazeConfig.LaserDim) * params.fade
	return 1 - math.clamp(alpha * params.haze, 0, 1)
end

local function laserRandomEndPosition(beam, spread, length, dt)
	beam.randomTimer -= dt
	if beam.randomTimer <= 0 then
		beam.randomTimer = RANDOM_REROLL_MIN + math.random() * (RANDOM_REROLL_MAX - RANDOM_REROLL_MIN)
		local scale = spread / RANDOM_SPREAD_REFERENCE
		beam.randomYawTarget = (math.random() * 2 - 1) * RANDOM_YAW_RANGE * scale
		beam.randomPitchTarget = (math.random() * 2 - 1) * RANDOM_PITCH_RANGE * scale
	end

	local k = math.clamp(dt * RANDOM_EASE_RATE, 0, 1)
	beam.randomYaw += (beam.randomYawTarget - beam.randomYaw) * k
	beam.randomPitch += (beam.randomPitchTarget - beam.randomPitch) * k

	return laserEndPosition(beam.randomYaw, beam.randomPitch, length)
end

Handlers[LightingTypes.FixtureType.Laser] = function(fixture, params)
	aimYoke(fixture, params.panA * PAN_RANGE_RAD, params.tiltA * TILT_RANGE_RAD)

	if not fixture.laserBeams then
		return
	end

	local laser = params.laser
	local spread = params.laserSpread
	local patternBlend = params.laserPatternBlend
	local randomBlend = params.laserRandomBlend
	local dt = params.dt
	local beamCount = #fixture.laserBeams
	local length = fixture.laserLength or DEFAULT_LASER_LENGTH

	local transparency = laserTransparency(params)
	local transparencyKey = math.floor(transparency * 128)
	if fixture._laserTransparencyKey ~= transparencyKey then
		fixture._laserTransparencyKey = transparencyKey
		fixture._laserTransparencySeq = NumberSequence.new(transparency)
	end
	local transparencySeq = fixture._laserTransparencySeq

	local color = ColorSequence.new(params.col)
	tintLens(fixture, params.col, if params.outputOff then 0 else params.fade)
	local width = laser.beamWidth * LASER_GLOW_WIDTH

	local hazeKey = math.floor(params.haze * 100)
	local brightness = nil
	if fixture._laserHazeKey ~= hazeKey then
		fixture._laserHazeKey = hazeKey
		brightness = hazeBrightness(params.haze)
	end

	for _, beam in ipairs(fixture.laserBeams) do
		if brightness then
			beam.beam.Brightness = brightness
		end
		local fanYaw, fanPitch = LaserPatterns.fan(beam.index, beamCount, spread)
		local coneYaw, conePitch = LaserPatterns.cone(beam.index, beamCount, spread)
		local arrangedPosition =
			laserEndPosition(fanYaw, fanPitch, length):Lerp(laserEndPosition(coneYaw, conePitch, length), patternBlend)

		local finalPosition = arrangedPosition
		if randomBlend > 0.001 then
			local randomPosition = laserRandomEndPosition(beam, spread, length, dt)
			finalPosition = arrangedPosition:Lerp(randomPosition, randomBlend)
		end
		beam.endA.Position = fixture.laserFrame * finalPosition

		if beam.beam.Width0 ~= width then
			beam.beam.Width0 = width
			beam.beam.Width1 = width
		end
		beam.beam.Color = color
		beam.beam.Transparency = transparencySeq
	end
end

local function isMover(fixtureType)
	return LightingTypes.Moving[fixtureType] == true
end

local MOVE_RAMP_TIME = 0.9

local STROBE_DIV = 8
local SWEEP_AMPLITUDE = 0.86

local COLOR_SPREAD = 0.6

local params = {}

local function sequencePace()
	return SequenceConfig.BarBeats / SequenceConfig.Stations
end

local SequencePatterns = {
	function(fixture)
		local hit = fixture.station * sequencePace()
		return hit, 1, (hit + SequenceConfig.BarBeats / 2) % SequenceConfig.BarBeats, SequenceConfig.EchoLevel
	end,
	function(fixture)
		local hit = fixture.station * sequencePace() / 2
		local second = hit + SequenceConfig.BarBeats / 2
		if fixture.side == 0 then
			return hit, 1, second, 1
		end
		local leads = (fixture.station % 2 == 0) == (fixture.side > 0)
		return if leads then hit else second, 1, nil, 0
	end,
	function(fixture)
		local pace = sequencePace() / 2
		local back = SequenceConfig.BarBeats - pace * (fixture.station + 1)
		return fixture.station * pace, 1, back, 1
	end,
	function(fixture)
		local hit = fixture.station * sequencePace() / 2 + fixture.lateral * SequenceConfig.SpreadBeats
		return hit, 1, hit + SequenceConfig.BarBeats / 2, 1
	end,
}

local function trail(sinceHit, tailBeats)
	if sinceHit < 0 then
		return 0
	end
	return math.max(0, 1 - sinceHit / tailBeats)
end

local function sequenceLevel(fixture, beats)
	local bar = math.floor(beats / SequenceConfig.BarBeats)
	local level

	if fixture.type == LightingTypes.FixtureType.Floor then
		level = trail(beats % 1, SequenceConfig.FloorTailBeats)
	elseif fixture.type == LightingTypes.FixtureType.Blinder then
		local distance = if bar % 2 == 0 then fixture.lateral else 1 - fixture.lateral
		level = trail((beats - distance * SequenceConfig.WallRippleBeats) % 1, SequenceConfig.WallTailBeats)
	else
		level = 0
		for age = 0, 1 do
			local pattern = SequencePatterns[(bar - age) % #SequencePatterns + 1]
			local intoBar = beats - (bar - age) * SequenceConfig.BarBeats
			local first, firstLevel, second, secondLevel = pattern(fixture)
			level = math.max(level, firstLevel * trail(intoBar - first, SequenceConfig.TailBeats))
			if second then
				level = math.max(level, secondLevel * trail(intoBar - second, SequenceConfig.TailBeats))
			end
		end
	end
	return math.max(level, SequenceConfig.EmberLevel)
end

RunService.RenderStepped:Connect(function(dt)
	local controls = state.controls
	stepPalette(LightingTypes.Palettes[controls.paletteIndex] or LightingTypes.Palettes[1], dt)

	local beats = beatPosition()
	local beatFraction = beats % 1

	local steady = not PlayerSettings.get("FlashingLights")
	local pulse = if steady then SteadyConfig.PulseLevel else (1 - beatFraction) ^ 3

	local energy = controls.energy
	local speed = math.max(0.05, controls.speed)

	local cyclesPerSecond
	if controls.bpmSync then
		cyclesPerSecond = (state.bpm / 60) / 4 * speed
	else
		cyclesPerSecond = 0.25 * speed
	end
	movePhase += dt * cyclesPerSecond * (2 * math.pi)
	if movePhase > 1e6 then
		movePhase -= 1e6
	end

	unisonRaw = approach(unisonRaw, controls.unison and 1 or 0, 1 / UNISON_TIME, dt)
	unisonAmount = smoothstep(unisonRaw)

	local groups = controls.groups

	local panMid = (controls.panMin + controls.panMax) * 0.5
	local panHalf = (controls.panMax - controls.panMin) * 0.5
	local tiltMid = (controls.tiltMin + controls.tiltMax) * 0.5
	local tiltHalf = (controls.tiltMax - controls.tiltMin) * 0.5

	local strobeActive = controls.strobe == true and not steady
	local strobeGate = 1
	if strobeActive then
		strobeGate = ((beats * STROBE_DIV) % 1 < 0.5) and 1 or 0
	end

	local phase = colorPhase()
	tintParticles(phase)
	readView()

	local laser = controls.laser
	laserSpreadCurrent += (laser.spread - laserSpreadCurrent) * math.clamp(dt * 4, 0, 1)

	beamSpreadCurrent += (controls.beamSpread - beamSpreadCurrent) * math.clamp(dt * BeamConfig.EaseRate, 0, 1)

	laserPatternBlend = approach(laserPatternBlend, (laser.pattern == "cone") and 1 or 0, 1 / PATTERN_BLEND_TIME, dt)
	local patternBlendEased = smoothstep(laserPatternBlend)

	laserRandomBlend = approach(laserRandomBlend, (laser.pattern == "random") and 1 or 0, 1 / RANDOM_BLEND_TIME, dt)
	local randomBlendEased = smoothstep(laserRandomBlend)

	local hardOff = controls.blackout == true

	local smokeLevel = LightingTypes.smokeLevel(controls, Workspace:GetServerTimeNow(), SmokeConfig)
	local dimmer = math.min(energy / HazeConfig.NormalBright, 1)
	local boost = math.max(energy - HazeConfig.NormalBright, 0) / (1 - HazeConfig.NormalBright)
	local brightHaze = HazeConfig.Normal + (HazeConfig.Max - HazeConfig.Normal) * boost
	local beamHaze = brightHaze * (1 + SmokeConfig.BeamBoost * smokeLevel)

	local flashGate = beats * FlashConfig.GateDivision
	local flashStep = math.floor(flashGate)
	local flashDecay = math.max(0, 1 - (flashGate - flashStep) * FlashConfig.Decay)

	for _, fixture in ipairs(fixtures) do
		local handler = Handlers[fixture.type]

		if handler and fixture.reactive ~= false then
			local strobing = strobeActive and not fixture.standalone
			local gate = if strobing then strobeGate else 1
			local sequenced = controls.sequence and fixture.station ~= nil
			local colorOffset = if sequenced
				then fixture.station / SequenceConfig.Stations * SequenceConfig.ColorSpread
				else fixture.colorSlot * COLOR_SPREAD
			local color = paletteColor(phase, colorOffset)

			local groupState = groups[fixture.group]
			local groupOn = if groupState then groupState.on else (fixture.group == "" or fixture.groupDefault)
			fixture.fade = approach(
				fixture.fade or (if groupOn then 1 else 0),
				if groupOn then 1 else 0,
				1 / (if groupOn then FadeConfig.InSeconds else FadeConfig.OutSeconds),
				dt
			)
			local fade = smoothstep(fixture.fade)

			local flashedByAll = controls.flashAll and not fixture.standalone
			local flashing = sequenced or (groupState ~= nil and (groupState.flash or flashedByAll))
			local flashLevel = nil
			if flashing and not hardOff then
				if steady then
					flashLevel = SteadyConfig.FlashLevel
				elseif sequenced then
					flashLevel = sequenceLevel(fixture, beats)
				else
					flashLevel = if (flashStep + fixture.flashSide) % 2 == 0 then flashDecay else 0
				end
			end
			local fixtureOff = hardOff or not (fade > 0 or flashLevel ~= nil)

			local enabled = (fade > 0 or flashing) and isMover(fixture.type) and fixture.movable ~= false
			fixture.moveAmount = approach(fixture.moveAmount, enabled and 1 or 0, 1 / MOVE_RAMP_TIME, dt)
			local moveEase = smoothstep(fixture.moveAmount)

			local panA, tiltA = 0, 0
			if isMover(fixture.type) and fixture.movable ~= false then
				local slot = fixture.moverSlot or 0
				local moverCount = moverCounts[fixture.standalone]
				local spreadOffset = (moverCount > 1) and (slot / moverCount * (2 * math.pi)) or 0

				local panOsc = math.sin(movePhase + spreadOffset)
				local panOscUnison = math.sin(movePhase)
				local tiltOsc = math.sin(movePhase + spreadOffset + math.pi / 2)
				local tiltOscUnison = math.sin(movePhase + math.pi / 2)

				local panSweep = panOsc + (panOscUnison - panOsc) * unisonAmount
				local tiltSweep = tiltOsc + (tiltOscUnison - tiltOsc) * unisonAmount

				local panTarget = panMid + panHalf * panSweep * SWEEP_AMPLITUDE
				local tiltTarget = tiltMid + tiltHalf * tiltSweep * SWEEP_AMPLITUDE

				panA = panMid + (panTarget - panMid) * moveEase * fixture.moveScale
				tiltA = tiltMid + (tiltTarget - tiltMid) * moveEase * fixture.moveScale
			end

			local intensity
			if fixtureOff then
				intensity = 0
			elseif flashLevel then
				intensity = flashLevel * gate * dimmer
			elseif strobing then
				intensity = gate * dimmer
			elseif controls.bpmSync then
				intensity = energy * (0.3 + 0.7 * pulse)
			else
				intensity = energy
			end
			if not fixtureOff and not flashLevel then
				intensity *= fade
			end

			params.col = color
			params.inten = intensity
			params.panA = panA
			params.tiltA = tiltA
			params.strobeActive = (flashLevel ~= nil and not steady) or strobing
			params.strobing = strobing
			params.steady = steady
			params.outputOff = fixtureOff
			params.flashLevel = flashLevel or 0
			params.fade = if flashLevel then 1 else fade * dimmer
			params.colorPhase = phase
			params.beats = beats
			params.beamSpread = beamSpreadCurrent
			local stageView = if fixture.standalone then 0 else StageView.level
			params.stageView = stageView
			params.lightBoost = 1 + StageConfig.LightBoost * stageView
			params.haze = beamHaze * (1 + StageConfig.BeamBoost * stageView)
			params.laser = laser
			params.laserSpread = laserSpreadCurrent
			params.laserPatternBlend = patternBlendEased
			params.laserRandomBlend = randomBlendEased
			params.dt = dt

			handler(fixture, params)
		end
	end
end)

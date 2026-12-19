local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LightingConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lighting"))
local LightingTypes = require(ReplicatedStorage:WaitForChild("Lighting"):WaitForChild("LightingTypes"))
local BuildConfig = LightingConfig.Build
local BeamConfig = LightingConfig.Beam
local HazeConfig = LightingConfig.Haze
local FlashConfig = LightingConfig.Flash
local FixtureConfig = LightingConfig.Fixture
local BlinderConfig = LightingConfig.Blinder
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
local dropSmoke = false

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

local fixtureMoverCount = 1

local CONFETTI_BURST = 90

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
	local blackout = controls.blackout == true

	for _, fixture in ipairs(fixtures) do
		if fixture.emitter then
			if fixture.type == LightingTypes.FixtureType.Smoke then
				fixture.emitter.Enabled = (not blackout) and (controls.smoke == true or dropSmoke)
			elseif fixture.type == LightingTypes.FixtureType.Bubbles then
				fixture.emitter.Enabled = (not blackout) and (controls.bubbles == true)
			end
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

local function findFloorTiles(model)
	local tiles = {}
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			local col = descendant:GetAttribute("Col")
			local row = descendant:GetAttribute("Row")
			if type(col) == "number" and type(row) == "number" then
				table.insert(tiles, { part = descendant, col = col, row = row })
			end
		end
	end
	return tiles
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
	fixture.flashSide = model:GetAttribute("Side")
	if fixture.beam then
		fixture.beam.Brightness = FlashConfig.BeamBrightness
	end
	fixture.flashIndex = model:GetAttribute("Index")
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

local function gatherFixtures()
	fixtures = {}
	local shapes = {}

	local rig = Workspace:FindFirstChild("LightingRig")
	if not rig then
		beamShapes = shapes
		return
	end

	local moverSlot = 0

	for _, model in ipairs(rig:GetDescendants()) do
		if model:IsA("Model") then
			local fixtureType = model:GetAttribute("FixtureType")
			if fixtureType then
				local yoke = model:FindFirstChild("Yoke", true)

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

					moveAmount = 0,
				}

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

				if LightingTypes.Moving[fixtureType] == true then
					fixture.moverSlot = moverSlot
					moverSlot += 1
				end

				if
					fixtureType == LightingTypes.FixtureType.Smoke
					or fixtureType == LightingTypes.FixtureType.Bubbles
				then
					fixture.emitter = findEmitter(model)
				elseif fixtureType == LightingTypes.FixtureType.Confetti then
					fixture.emitters = findEmitters(model)
				end

				if fixtureType == LightingTypes.FixtureType.Laser and yoke then
					local carrier = if fixture.head and fixture.head:FindFirstChild("Beams") then fixture.head else yoke
					fixture.laserBeams, fixture.laserLength, fixture.laserFrame = buildLaserBeams(carrier)
				end

				if fixtureType == LightingTypes.FixtureType.Flash then
					findFlashParts(fixture, model)
				elseif fixtureType == LightingTypes.FixtureType.Floor then
					fixture.tiles = findFloorTiles(model)
				elseif fixtureType == LightingTypes.FixtureType.Screen then
					findScreenParts(fixture, model)
				elseif fixtureType == LightingTypes.FixtureType.Blinder then
					fixture.column = model:GetAttribute("Column")
				end

				table.insert(fixtures, fixture)
			end
		end
	end

	beamShapes = shapes
	fixtureMoverCount = math.max(1, moverSlot)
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

local WHITE = Color3.new(1, 1, 1)
local Handlers = {}

local PAN_RANGE_RAD = math.rad(120)
local TILT_RANGE_RAD = math.rad(75)

local LENS_OFF_COLOR = Color3.fromRGB(18, 18, 22)

local function aimYoke(fixture, panRadians, tiltRadians, freezeMotion)
	if not (fixture.yoke and fixture.yokeHome) or freezeMotion then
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
	aimYoke(fixture, params.panA * PAN_RANGE_RAD, params.tiltA * TILT_RANGE_RAD, params.freezeMotion)
	shapeBeam(fixture, params.beamSpread)

	if fixture.beam then
		fixture.beam.Color = ColorSequence.new(params.col)

		local lit = math.clamp(params.inten, 0, 1)
		local base = if params.strobeActive then HazeConfig.StrobeAlpha else HazeConfig.BeamAlpha
		local shown = if params.strobeActive or params.outputOff
			then lit
			else FixtureConfig.BeamFloor + (1 - FixtureConfig.BeamFloor) * lit
		local alpha = math.clamp(shown * base * params.haze, 0, 1)
		local key = math.floor(alpha * 128)
		if fixture._beamTransparencyKey ~= key then
			fixture._beamTransparencyKey = key
			fixture.beam.Transparency = NumberSequence.new(1 - alpha)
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
			* (if params.strobeActive then FixtureConfig.WashStrobeBrightness else FixtureConfig.WashBrightness)
	end
end

Handlers[LightingTypes.FixtureType.Blinder] = function(fixture, params)
	if not (fixture.lens and fixture.column) then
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
			level = BlinderConfig.IdleLevel + (BlinderConfig.PulseLevel - BlinderConfig.IdleLevel) * lit * wave
		end
		if params.flash then
			local gate = params.beats * FlashConfig.GateDivision
			local step = math.floor(gate)
			if (step + fixture.column) % 2 == 0 then
				level = math.max(level, 1 - (gate - step) * FlashConfig.Decay)
			end
		end
	end

	local key = math.floor(level * 64)
	if fixture._blinderKey == key then
		return
	end
	fixture._blinderKey = key

	local color = BlinderConfig.WarmColor:Lerp(BlinderConfig.HotColor, level ^ BlinderConfig.HotCurve)
	fixture.lens.Color = LENS_OFF_COLOR:Lerp(color, level)
	if fixture.light then
		fixture.light.Color = color
		fixture.light.Brightness = level * BlinderConfig.LightBrightness
	end
end

local FloorConfig = LightingConfig.Floor
local ScreenConfig = LightingConfig.Screen
local FLOOR_DARK = Color3.fromRGB(6, 6, 10)
local FLASH_WHITE = Color3.new(1, 1, 1)

local function mixWhite(color, whiteMix)
	if whiteMix > 0 then
		return color:Lerp(FLASH_WHITE, whiteMix)
	end
	return color
end

Handlers[LightingTypes.FixtureType.Flash] = function(fixture, params)
	if not fixture.flashOrigin then
		return
	end

	local level = 0
	if params.flash and not params.outputOff then
		local gate = params.beats * FlashConfig.GateDivision
		local step = math.floor(gate)
		if (step + fixture.flashSide) % 2 == 0 then
			level = math.max(0, 1 - (gate - step) * FlashConfig.Decay)
		end
	end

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
	local color = params.col:Lerp(WHITE, FlashConfig.WhiteMix)

	if fixture.head then
		aimYoke(fixture, yaw, 0, false)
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
		fixture.beam.Transparency = NumberSequence.new(1 - level * FlashConfig.Alpha)
	end
	if fixture.light then
		fixture.light.Color = color
		fixture.light.Brightness = level * FlashConfig.LightBrightness
	end
end

Handlers[LightingTypes.FixtureType.Floor] = function(fixture, params)
	if not fixture.tiles then
		return
	end
	local beatIndex = math.floor(params.beats)
	for _, tile in fixture.tiles do
		local level = 0
		if not params.outputOff then
			local on = (tile.col + tile.row + beatIndex) % 2 == 0
			level = params.inten * (if on then 1 else FloorConfig.OffLevel)
		end
		local color = gradientColor(params.palette, params.colorPhase, (tile.col + tile.row) * FloorConfig.ColorStep)
		tile.part.Color = FLOOR_DARK:Lerp(mixWhite(color, params.whiteMix), math.clamp(level, 0, 1))
	end
end

Handlers[LightingTypes.FixtureType.Screen] = function(fixture, params)
	if not fixture.gui then
		return
	end
	local palette, phase, whiteMix = params.palette, params.colorPhase, params.whiteMix
	if fixture.gradient then
		local spread = ScreenConfig.GradientSpread
		fixture.gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, mixWhite(gradientColor(palette, phase, 0), whiteMix)),
			ColorSequenceKeypoint.new(0.5, mixWhite(gradientColor(palette, phase, spread), whiteMix)),
			ColorSequenceKeypoint.new(1, mixWhite(gradientColor(palette, phase, spread * 2), whiteMix)),
		})
	end
	local scroll = (params.beats / ScreenConfig.ScrollBeats) % 1
	for slot, wave in fixture.waves do
		wave.Position = UDim2.fromScale(slot - 1 - scroll, 0)
		wave.ImageColor3 = params.col
	end
	fixture.gui.Brightness = if params.outputOff
		then 0
		else ScreenConfig.BaseBrightness + ScreenConfig.PulseBrightness * math.clamp(params.inten, 0, 1)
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
	local alpha = if params.strobeActive then lit else HazeConfig.LaserAlpha - (1 - lit) * HazeConfig.LaserDim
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
	aimYoke(fixture, params.panA * PAN_RANGE_RAD, params.tiltA * TILT_RANGE_RAD, params.freezeMotion)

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
	tintLens(fixture, params.col, params.outputOff and 0 or 1)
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

local function movementEnabled(fixture, groups)
	if not isMover(fixture.type) then
		return false
	end
	if fixture.movable == false then
		return false
	end
	if fixture.group == nil or fixture.group == "" then
		return true
	end
	return groups[fixture.group] == true
end

local MOVE_RAMP_TIME = 0.9

local STROBE_DIV = 8

local COLOR_SPREAD = 0.6

local BUILD_STROBE_DIVISIONS = { 1, 2, 4, 8 }
local DROP_FLASH_BEATS = 1

local firedDropAt = 0

local params = {}

local function buildPhase(controls, now, beatLength)
	local buildAmount = 0
	if controls.build and controls.buildStart > 0 then
		buildAmount = math.clamp((now - controls.buildStart) / (BuildConfig.RampBeats * beatLength), 0, 1)
	end
	local gap = false
	local afterglow = nil
	local beatsSinceDrop = 0
	if not controls.build and controls.dropAt > 0 then
		if now < controls.dropAt then
			gap = true
		else
			beatsSinceDrop = (now - controls.dropAt) / beatLength
			if beatsSinceDrop < BuildConfig.AfterglowBeats then
				afterglow = beatsSinceDrop / BuildConfig.AfterglowBeats
			end
		end
	end
	return buildAmount, gap, afterglow, beatsSinceDrop
end

RunService.RenderStepped:Connect(function(dt)
	local controls = state.controls
	local palette = LightingTypes.Palettes[controls.paletteIndex] or LightingTypes.Palettes[1]

	local beats = beatPosition()
	local beatFraction = beats % 1

	local pulse = (1 - beatFraction) ^ 3

	local now = Workspace:GetServerTimeNow()
	local beatLength = 60 / state.bpm
	local buildAmount, dropGap, afterglow, beatsSinceDrop = buildPhase(controls, now, beatLength)

	if controls.dropAt > 0 and now >= controls.dropAt and firedDropAt ~= controls.dropAt then
		firedDropAt = controls.dropAt
		if beatsSinceDrop < DROP_FLASH_BEATS then
			fireConfetti()
		end
	end
	local smokeWanted = afterglow ~= nil
	if smokeWanted ~= dropSmoke then
		dropSmoke = smokeWanted
		applyEmitterToggles()
	end

	local energy = controls.energy
	if afterglow then
		energy += (1 - energy) * (1 - afterglow)
	end

	local speed = math.max(0.05, controls.speed)
		* (1 + BuildConfig.SpeedUp * buildAmount)
		* (1 + BuildConfig.DropSpeedUp * (if afterglow then 1 - afterglow else 0))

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

	local amplitude = (0.3 + 0.7 * energy) * (1 - BuildConfig.Converge * buildAmount)
	local groups = controls.groups

	local moverCount = fixtureMoverCount

	local panMid = (controls.panMin + controls.panMax) * 0.5
	local panHalf = (controls.panMax - controls.panMin) * 0.5
	local tiltMid = (controls.tiltMin + controls.tiltMax) * 0.5
	local tiltHalf = (controls.tiltMax - controls.tiltMin) * 0.5

	local strobeActive = controls.strobe == true
	local strobeGate = 1
	if strobeActive then
		strobeGate = ((beats * STROBE_DIV) % 1 < 0.5) and 1 or 0
	end

	local buildDivision =
		BUILD_STROBE_DIVISIONS[math.min(#BUILD_STROBE_DIVISIONS, math.floor(buildAmount * #BUILD_STROBE_DIVISIONS) + 1)]
	local buildGate = ((beats * buildDivision) % 1 < 0.5) and 1 or 0
	local dropFlash = if afterglow and beatsSinceDrop < DROP_FLASH_BEATS
		then (1 - beatsSinceDrop / DROP_FLASH_BEATS) ^ 2
		else 0
	local whiteMix = math.max(BuildConfig.WhiteMix * buildAmount, dropFlash)

	local phase = colorPhase()

	local laser = controls.laser
	local laserSpreadTarget = laser.spread * (1 - BuildConfig.LaserNarrow * buildAmount)
	laserSpreadCurrent += (laserSpreadTarget - laserSpreadCurrent) * math.clamp(dt * 4, 0, 1)

	beamSpreadCurrent += (controls.beamSpread - beamSpreadCurrent) * math.clamp(dt * BeamConfig.EaseRate, 0, 1)

	laserPatternBlend = approach(laserPatternBlend, (laser.pattern == "cone") and 1 or 0, 1 / PATTERN_BLEND_TIME, dt)
	local patternBlendEased = smoothstep(laserPatternBlend)

	laserRandomBlend = approach(laserRandomBlend, (laser.pattern == "random") and 1 or 0, 1 / RANDOM_BLEND_TIME, dt)
	local randomBlendEased = smoothstep(laserRandomBlend)

	local outputOff = (controls.blackout == true) or (controls.lightsOff == true) or dropGap
	local freezeMotion = (controls.blackout == true)

	for index, fixture in ipairs(fixtures) do
		local handler = Handlers[fixture.type]

		if handler and fixture.reactive ~= false then
			local color = gradientColor(palette, phase, (index - 1) * COLOR_SPREAD)
			if whiteMix > 0 then
				color = color:Lerp(WHITE, whiteMix)
			end

			local enabled = movementEnabled(fixture, groups)
			fixture.moveAmount = approach(fixture.moveAmount, enabled and 1 or 0, 1 / MOVE_RAMP_TIME, dt)
			local moveEase = smoothstep(fixture.moveAmount)

			local panA, tiltA = 0, 0
			if isMover(fixture.type) and fixture.movable ~= false and not freezeMotion then
				local slot = fixture.moverSlot or 0
				local spreadOffset = (moverCount > 1) and (slot / moverCount * (2 * math.pi)) or 0

				local panOsc = math.sin(movePhase + spreadOffset)
				local panOscUnison = math.sin(movePhase)
				local tiltOsc = math.sin(movePhase + spreadOffset + math.pi / 2)
				local tiltOscUnison = math.sin(movePhase + math.pi / 2)

				local panSweep = panOsc + (panOscUnison - panOsc) * unisonAmount
				local tiltSweep = tiltOsc + (tiltOscUnison - tiltOsc) * unisonAmount

				local panTarget = panMid + panHalf * panSweep * amplitude
				local tiltTarget = tiltMid + tiltHalf * tiltSweep * amplitude

				panA = panMid + (panTarget - panMid) * moveEase
				tiltA = tiltMid + (tiltTarget - tiltMid) * moveEase
			end

			local intensity
			if outputOff then
				intensity = 0
			elseif strobeActive then
				intensity = strobeGate
			elseif controls.bpmSync or afterglow then
				intensity = energy * (0.3 + 0.7 * pulse)
			else
				intensity = energy
			end
			if not outputOff then
				if buildAmount > 0 then
					intensity += (buildGate - intensity) * buildAmount
				end
				intensity = math.max(intensity, dropFlash)
			end

			params.col = color
			params.inten = intensity
			params.panA = panA
			params.tiltA = tiltA
			params.strobeActive = strobeActive or buildAmount > 0.5 or dropFlash > 0
			params.outputOff = outputOff
			params.freezeMotion = freezeMotion
			params.palette = palette
			params.colorPhase = phase
			params.beats = beats
			params.whiteMix = whiteMix
			params.beamSpread = beamSpreadCurrent
			params.haze = controls.haze
			params.flash = controls.flash
			params.laser = laser
			params.laserSpread = laserSpreadCurrent
			params.laserPatternBlend = patternBlendEased
			params.laserRandomBlend = randomBlendEased
			params.dt = dt

			handler(fixture, params)
		end
	end
end)

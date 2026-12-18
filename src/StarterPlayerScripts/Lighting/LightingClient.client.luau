local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LightingTypes = require(ReplicatedStorage:WaitForChild("Lighting"):WaitForChild("LightingTypes"))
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

local fixtureMoverCount = 1

local CONFETTI_BURST = 90

fireConfetti = function()
	for _, fixture in ipairs(fixtures) do
		if fixture.type == LightingTypes.FixtureType.Confetti and fixture.emitter then
			fixture.emitter:Emit(CONFETTI_BURST)
		end
	end
end

applyEmitterToggles = function()
	local controls = state.controls
	local blackout = controls.blackout == true

	for _, fixture in ipairs(fixtures) do
		if fixture.emitter then
			if fixture.type == LightingTypes.FixtureType.Smoke then
				fixture.emitter.Enabled = (not blackout) and (controls.smoke == true)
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

local DEFAULT_LASER_LENGTH = 40

local function buildLaserBeams(yoke)
	local beamsFolder = yoke:FindFirstChild("Beams")
	if not beamsFolder then
		return nil, DEFAULT_LASER_LENGTH
	end

	local beams = {}
	for _, beam in ipairs(beamsFolder:GetChildren()) do
		if beam:IsA("Beam") then
			local index = tonumber(string.match(beam.Name, "_(%d+)$"))
			local endAttachment = index and yoke:FindFirstChild("End_" .. index)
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
	local emitter = yoke:FindFirstChild("Emitter")
	if emitter and beams[1] then
		length = (beams[1].endA.Position - emitter.Position).Magnitude
	end

	return beams, length
end

local function gatherFixtures()
	fixtures = {}

	local rig = Workspace:FindFirstChild("LightingRig")
	if not rig then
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
					fixture.yokeHome = yoke.CFrame
				end

				if LightingTypes.Moving[fixtureType] == true then
					fixture.moverSlot = moverSlot
					moverSlot += 1
				end

				if
					fixtureType == LightingTypes.FixtureType.Smoke
					or fixtureType == LightingTypes.FixtureType.Bubbles
					or fixtureType == LightingTypes.FixtureType.Confetti
				then
					fixture.emitter = findEmitter(model)
				end

				if fixtureType == LightingTypes.FixtureType.Laser and yoke then
					fixture.laserBeams, fixture.laserLength = buildLaserBeams(yoke)
				end

				table.insert(fixtures, fixture)
			end
		end
	end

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

local function watchRig()
	gatherFixtures()
	applyEmitterToggles()

	local rig = Workspace:FindFirstChild("LightingRig")
	if rig then
		rig.DescendantAdded:Connect(scheduleGather)
		rig.DescendantRemoving:Connect(scheduleGather)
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

local Handlers = {}

local PAN_RANGE_RAD = math.rad(120)
local TILT_RANGE_RAD = math.rad(75)

local function aimYoke(fixture, params)
	if not (fixture.yoke and fixture.yokeHome) or params.freezeMotion then
		return
	end
	local rotation = CFrame.Angles(0, params.panA * PAN_RANGE_RAD, 0)
		* CFrame.Angles(params.tiltA * TILT_RANGE_RAD, 0, 0)
	fixture.yoke.CFrame = fixture.yokeHome * rotation
end

local function renderMovingHead(fixture, params)
	aimYoke(fixture, params)

	if fixture.beam then
		fixture.beam.Color = ColorSequence.new(params.col)

		local lit = math.clamp(params.inten, 0, 1)
		local key = math.floor(lit * 64) + (params.strobeActive and 1000 or 0)
		if fixture._beamTransparencyKey ~= key then
			fixture._beamTransparencyKey = key
			local nearTransparency = 1 - lit * (params.strobeActive and 0.85 or 0.8)
			local farTransparency = 1 - lit * (params.strobeActive and 0.45 or 0.15)
			fixture.beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, nearTransparency),
				NumberSequenceKeypoint.new(1, farTransparency),
			})
		end
	end

	if fixture.light then
		fixture.light.Color = params.col
		fixture.light.Brightness = params.inten * (params.strobeActive and 6 or 4)
	end
end

Handlers[LightingTypes.FixtureType.Spotlight] = renderMovingHead
Handlers[LightingTypes.FixtureType.Beam] = renderMovingHead

Handlers[LightingTypes.FixtureType.Wash] = function(fixture, params)
	if fixture.lens then
		fixture.lens.Color = params.col
		fixture.lens.Transparency = 1 - math.clamp(params.inten, 0, 1) * (params.strobeActive and 1 or 0.7)
	end
	if fixture.light then
		fixture.light.Color = params.col
		fixture.light.Brightness = params.inten * (params.strobeActive and 4 or 2.5)
	end
end

local LaserPatterns = LightingTypes.LaserPatterns
local function laserEndPosition(yaw, pitch, length)
	return CFrame.Angles(0, 0, yaw) * CFrame.Angles(pitch, 0, 0) * Vector3.new(0, -length, 0)
end

local function laserTransparency(params)
	if params.outputOff then
		return 1
	elseif params.strobeActive then
		return 1 - params.inten
	end
	local lit = math.clamp(params.inten, 0, 1)
	return 0.05 + (1 - lit) * 0.5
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
	aimYoke(fixture, params)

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

	for _, beam in ipairs(fixture.laserBeams) do
		local fanYaw, fanPitch = LaserPatterns.fan(beam.index, beamCount, spread)
		local coneYaw, conePitch = LaserPatterns.cone(beam.index, beamCount, spread)
		local arrangedPosition =
			laserEndPosition(fanYaw, fanPitch, length):Lerp(laserEndPosition(coneYaw, conePitch, length), patternBlend)

		local finalPosition = arrangedPosition
		if randomBlend > 0.001 then
			local randomPosition = laserRandomEndPosition(beam, spread, length, dt)
			finalPosition = arrangedPosition:Lerp(randomPosition, randomBlend)
		end
		beam.endA.Position = finalPosition

		if beam.beam.Width0 ~= laser.beamWidth then
			beam.beam.Width0 = laser.beamWidth
			beam.beam.Width1 = laser.beamWidth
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

local params = {}

RunService.RenderStepped:Connect(function(dt)
	local controls = state.controls
	local palette = LightingTypes.Palettes[controls.paletteIndex] or LightingTypes.Palettes[1]

	local beats = beatPosition()
	local beatFraction = beats % 1

	local pulse = (1 - beatFraction) ^ 3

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

	local amplitude = 0.3 + 0.7 * energy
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

	local phase = colorPhase()

	local laser = controls.laser
	laserSpreadCurrent += (laser.spread - laserSpreadCurrent) * math.clamp(dt * 4, 0, 1)

	laserPatternBlend = approach(laserPatternBlend, (laser.pattern == "cone") and 1 or 0, 1 / PATTERN_BLEND_TIME, dt)
	local patternBlendEased = smoothstep(laserPatternBlend)

	laserRandomBlend = approach(laserRandomBlend, (laser.pattern == "random") and 1 or 0, 1 / RANDOM_BLEND_TIME, dt)
	local randomBlendEased = smoothstep(laserRandomBlend)

	local outputOff = (controls.blackout == true) or (controls.lightsOff == true)
	local freezeMotion = (controls.blackout == true)

	for index, fixture in ipairs(fixtures) do
		local handler = Handlers[fixture.type]

		if handler and fixture.reactive ~= false then
			local color = gradientColor(palette, phase, (index - 1) * COLOR_SPREAD)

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
			elseif controls.bpmSync then
				intensity = energy * (0.3 + 0.7 * pulse)
			else
				intensity = energy
			end

			params.col = color
			params.inten = intensity
			params.panA = panA
			params.tiltA = tiltA
			params.strobeActive = strobeActive
			params.outputOff = outputOff
			params.freezeMotion = freezeMotion
			params.laser = laser
			params.laserSpread = laserSpreadCurrent
			params.laserPatternBlend = patternBlendEased
			params.laserRandomBlend = randomBlendEased
			params.dt = dt

			handler(fixture, params)
		end
	end
end)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local DJSystem = require(ServerScriptService.DJ.DJSystem)
local LightingConfig = require(ReplicatedStorage.Config.Lighting)
local LightingTypes = require(ReplicatedStorage.Lighting.LightingTypes)
local BuildConfig = LightingConfig.Build

local lightingEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_Lighting")

local controls = LightingTypes.defaultControls()

local currentBPM = 120
local beatAnchor = workspace:GetServerTimeNow()

local BEATS_PER_COLOR_STEP = 4
local colorAnchor = workspace:GetServerTimeNow()
local colorPeriod = (60 / currentBPM) * BEATS_PER_COLOR_STEP

local function setColorPeriod(newPeriod)
	if newPeriod == colorPeriod or newPeriod <= 0 then
		return
	end

	local now = workspace:GetServerTimeNow()
	local phase = (now - colorAnchor) / colorPeriod
	colorAnchor = now - phase * newPeriod
	colorPeriod = newPeriod
end

local function setBPM(newBPM)
	if newBPM == currentBPM then
		return
	end

	local now = workspace:GetServerTimeNow()

	local oldBeatLength = 60 / currentBPM
	local phase = ((now - beatAnchor) % oldBeatLength) / oldBeatLength

	local newBeatLength = 60 / newBPM
	beatAnchor = now - phase * newBeatLength
	currentBPM = newBPM
end

local BEAT_ANCHOR_TOLERANCE = 0.012

local function activeDeck(): (number?, number?)
	local deck1 = DJSystem.GetState(1)
	local deck2 = DJSystem.GetState(2)
	local crossfader = DJSystem.GetCrossfaderPos()

	local pick
	if deck1.isPlaying and deck2.isPlaying then
		pick = if crossfader < 0.5 then 1 else 2
	elseif deck1.isPlaying then
		pick = 1
	elseif deck2.isPlaying then
		pick = 2
	end

	local state = if pick == 1 then deck1 elseif pick == 2 then deck2 else nil
	if state and state.bpm and state.bpm > 0 then
		return pick, state.bpm
	end
	return nil, nil
end

local function lockToDeckGrid(index: number): boolean
	local anchor = DJSystem.GetBeatAnchor(index)
	if not anchor then
		return false
	end
	local beatLength = 60 / currentBPM
	local drift = ((anchor - beatAnchor + beatLength / 2) % beatLength) - beatLength / 2
	if math.abs(drift) <= BEAT_ANCHOR_TOLERANCE then
		return false
	end
	beatAnchor += drift
	return true
end

local function nextBeatAfter(time: number): number
	local beatLength = 60 / currentBPM
	return beatAnchor + math.ceil((time - beatAnchor) / beatLength) * beatLength
end

local function applyBuild(value: any): boolean
	if type(value) ~= "boolean" or value == controls.build then
		return false
	end
	local now = workspace:GetServerTimeNow()
	controls.build = value
	if value then
		controls.buildStart = now
		controls.dropAt = 0
	else
		controls.dropAt = nextBeatAfter(now + BuildConfig.DropLeadBeats * 60 / currentBPM)
	end
	return true
end

local function buildStatePacket()
	return {
		kind = "state",
		controls = controls,
		bpm = currentBPM,
		beatAnchor = beatAnchor,
		colorAnchor = colorAnchor,
		colorPeriod = colorPeriod,
	}
end

local function broadcast()
	lightingEvent:FireAllClients(buildStatePacket())
end

local function pushTo(player)
	lightingEvent:FireClient(player, buildStatePacket())
end

Players.PlayerAdded:Connect(function(player)
	task.defer(pushTo, player)
end)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(pushTo, player)
end

local MAX_GROUPS = 64
local MAX_GROUP_NAME_LENGTH = 40
local MIN_CONTROL_INTERVAL = 0.03

local lastControlAt = {}
local pendingControls = {}
local flushScheduled = {}
Players.PlayerRemoving:Connect(function(player)
	lastControlAt[player] = nil
	pendingControls[player] = nil
	flushScheduled[player] = nil
end)

local function numberInRange(min, max)
	return function(value)
		if type(value) ~= "number" then
			return false
		end
		return true, math.clamp(value, min, max)
	end
end

local function boolean(value)
	return type(value) == "boolean", value
end

local Validators = {
	paletteIndex = function(value)
		if type(value) ~= "number" then
			return false
		end
		return true, math.clamp(math.floor(value), 1, #LightingTypes.Palettes)
	end,

	energy = numberInRange(0, 1),
	speed = numberInRange(0, 3),
	beamSpread = numberInRange(0, LightingConfig.Beam.MaxSpread),
	haze = numberInRange(0, LightingConfig.Haze.Max),
	flash = boolean,

	panMin = numberInRange(-1, 1),
	panMax = numberInRange(-1, 1),
	tiltMin = numberInRange(-1, 1),
	tiltMax = numberInRange(-1, 1),

	bpmSync = boolean,
	unison = boolean,
	lightsOff = boolean,
	blackout = boolean,
	strobe = boolean,
	smoke = boolean,
	bubbles = boolean,
}

local function applyScalar(key, value)
	local validate = Validators[key]
	if not validate then
		return false
	end

	local ok, sanitized = validate(value)
	if not ok then
		return false
	end

	controls[key] = sanitized
	return true
end

local function applyGroup(value)
	if type(value) ~= "table" then
		return false
	end
	if type(value.name) ~= "string" or type(value.on) ~= "boolean" then
		return false
	end
	if value.name == "" then
		return false
	end

	local name = string.sub(value.name, 1, MAX_GROUP_NAME_LENGTH)

	if controls.groups[name] == nil then
		local count = 0
		for _ in pairs(controls.groups) do
			count += 1
		end
		if count >= MAX_GROUPS then
			return false
		end
	end

	controls.groups[name] = value.on
	return true
end

local function applyLaser(value)
	if type(value) ~= "table" then
		return false
	end

	local changed = false

	if type(value.pattern) == "string" and LightingTypes.LaserPatterns[value.pattern] then
		controls.laser.pattern = value.pattern
		changed = true
	end

	if type(value.spread) == "number" then
		controls.laser.spread = math.clamp(value.spread, 0, 1.4)
		changed = true
	end

	if type(value.beamWidth) == "number" then
		controls.laser.beamWidth = math.clamp(value.beamWidth, 0.05, 1.0)
		changed = true
	end

	return changed
end

local function applyRange(prefix, value)
	if type(value) ~= "table" then
		return false
	end
	if type(value.min) ~= "number" or type(value.max) ~= "number" then
		return false
	end

	controls[prefix .. "Min"] = math.clamp(value.min, -1, 1)
	controls[prefix .. "Max"] = math.clamp(value.max, -1, 1)
	return true
end

local function applyControl(key, value)
	if key == "build" then
		return applyBuild(value)
	elseif key == "group" then
		return applyGroup(value)
	elseif key == "laser" then
		return applyLaser(value)
	elseif key == "panRange" then
		return applyRange("pan", value)
	elseif key == "tiltRange" then
		return applyRange("tilt", value)
	end
	return applyScalar(key, value)
end

local function pendingSlot(key: any, value: any): string?
	if key == "group" then
		return if type(value) == "table" and type(value.name) == "string"
			then "group:" .. string.sub(value.name, 1, MAX_GROUP_NAME_LENGTH)
			else nil
	elseif key == "laser" or key == "panRange" or key == "tiltRange" or key == "build" or Validators[key] then
		return key
	end
	return nil
end

local function flushPending(player: Player)
	flushScheduled[player] = nil
	local pending = pendingControls[player]
	pendingControls[player] = nil
	if not pending or DJSystem.GetBoothHolder() ~= player then
		return
	end
	local changed = false
	for _, entry in pending do
		if applyControl(entry.key, entry.value) then
			changed = true
		end
	end
	lastControlAt[player] = os.clock()
	if changed then
		broadcast()
	end
end

lightingEvent.OnServerEvent:Connect(function(player, args)
	if type(args) ~= "table" or args.kind ~= "control" then
		return
	end

	if DJSystem.GetBoothHolder() ~= player then
		return
	end

	local now = os.clock()
	local previous = lastControlAt[player]
	local throttled = previous ~= nil and (now - previous) < MIN_CONTROL_INTERVAL

	if args.key == "confetti" then
		if not throttled then
			lastControlAt[player] = now
			lightingEvent:FireAllClients({ kind = "confetti" })
		end
		return
	end

	local slot = pendingSlot(args.key, args.value)
	if not slot then
		return
	end

	if throttled then
		local pending = pendingControls[player] or {}
		pendingControls[player] = pending
		local existing = pending[slot]
		if args.key == "laser" and existing and type(existing.value) == "table" and type(args.value) == "table" then
			for field, fieldValue in args.value do
				existing.value[field] = fieldValue
			end
		else
			pending[slot] = { key = args.key, value = args.value }
		end
		if not flushScheduled[player] then
			flushScheduled[player] = true
			task.delay(MIN_CONTROL_INTERVAL - (now - previous), flushPending, player)
		end
		return
	end

	if applyControl(args.key, args.value) then
		lastControlAt[player] = now
		broadcast()
	end
end)

local KEEPALIVE_INTERVAL = 2
local sinceKeepalive = 0

RunService.Heartbeat:Connect(function(dt)
	local changed = false
	local deckIndex, bpm = activeDeck()
	if bpm and math.abs(bpm - currentBPM) > 0.01 then
		setBPM(bpm)
		changed = true
	end
	if deckIndex and lockToDeckGrid(deckIndex) then
		changed = true
	end

	if controls.build then
		local held = workspace:GetServerTimeNow() - controls.buildStart
		if DJSystem.GetBoothHolder() == nil or held > BuildConfig.MaxHoldBeats * 60 / currentBPM then
			controls.build = false
			controls.dropAt = 0
			changed = true
		end
	end

	if controls.flash and DJSystem.GetBoothHolder() == nil then
		controls.flash = false
		changed = true
	end

	local desiredPeriod = (60 / currentBPM) * BEATS_PER_COLOR_STEP
	if math.abs(desiredPeriod - colorPeriod) > 1e-4 then
		setColorPeriod(desiredPeriod)
		changed = true
	end

	sinceKeepalive += dt
	if changed or sinceKeepalive >= KEEPALIVE_INTERVAL then
		sinceKeepalive = 0
		broadcast()
	end
end)

local function seedGroupsFromRig()
	local rig = workspace:FindFirstChild("LightingRig")
	if not rig then
		return
	end

	for _, model in ipairs(rig:GetDescendants()) do
		if model:IsA("Model") and model:GetAttribute("FixtureType") then
			local group = model:GetAttribute("Group")
			if type(group) == "string" and group ~= "" then
				if controls.groups[group] == nil then
					controls.groups[group] = false
				end
				if model:GetAttribute("GroupActive") == true then
					controls.groups[group] = true
				end
			end
		end
	end
end

seedGroupsFromRig()
broadcast()

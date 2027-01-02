local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DJConfig = require(ReplicatedStorage.Config.DJ)
local DJMic = require(script.Parent.DJMic)
local DebugConfig = require(ReplicatedStorage.Config.Debug)

local Config = DJConfig.Deck

local CROSSFADE_CURVE = "equal_power"
local CROSSFADER_CUTOFF = 0.05
local CROSSFADE_STEPS = 30
local LOOP_SNAP_SECONDS = math.max(0.01, 1 / 60 * 0.5)
local TRACK_END_MARGIN_SECONDS = 0.05
local SEEK_END_MARGIN_SECONDS = 0.1
local REVERB_DECAY_SECONDS = 2
local ECHO_DELAY_SECONDS = 0.375
local ECHO_FEEDBACK = 0.4
local FX_WET_LEVEL_DB = -6
local DISTORTION_LEVEL = 0.4
local FILTER_DEADZONE = 0.03
local FILTER_LOWPASS_MIN_HZ = 250
local FILTER_HIGHPASS_MAX_HZ = 6000
local FILTER_OPEN_LOW_HZ = 20000
local FILTER_OPEN_HIGH_HZ = 30
local FILTER_Q = 1.4
local ROOM_FILTER_Q = 0.707
local TEMPO_FOLLOW_EPSILON = 1e-4
local GLIDE_STEPS = 40

local DJSystem = {}

DJSystem.Library = require(script.Parent.TrackLibrary)
DJSystem.PresetCrates = require(script.Parent.Crates)
DJSystem.NamesResolved = false

local decks = {}
local output = nil
local masterInput = nil
local boothHolder: Player? = nil
local holderHasFullLights = false
local crossfadeToken = 0
local indexByAsset = {}
for index, track in DJSystem.Library do
	indexByAsset[track.id] = index
end

local eqState = {
	[1] = { lo = 0, mid = 0, hi = 0, loKilled = false, midKilled = false, hiKilled = false },
	[2] = { lo = 0, mid = 0, hi = 0, loKilled = false, midKilled = false, hiKilled = false },
}

local fxState = {
	[1] = { reverb = false, echo = false, distortion = false },
	[2] = { reverb = false, echo = false, distortion = false },
}

local glideTokens = { [1] = 0, [2] = 0 }

local function log(message: string)
	if DebugConfig.Logging then
		print("[DJ] " .. message)
	end
end

local function clampEq(value: number): number
	return math.clamp(value, -Config.EqRangeDb, Config.EqRangeDb)
end

local function wire(parent: Instance, source: Instance, sourceName: string, target: Instance, targetName: string)
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.SourceName = sourceName
	w.TargetInstance = target
	w.TargetName = targetName
	w.Parent = parent
end

local function create(className: string, name: string, parent: Instance, props: { [string]: any }?)
	local instance = Instance.new(className)
	instance.Name = name
	for key, value in props or {} do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function buildDeck(index: number, parent: Instance)
	local prefix = "Deck" .. index .. "_"
	local player = create("AudioPlayer", prefix .. "Player", parent)
	local trim = create("AudioFader", prefix .. "Trim", parent, { Volume = Config.DefaultVolume })
	local eq = create("AudioEqualizer", prefix .. "EQ", parent, { LowGain = 0, MidGain = 0, HighGain = 0 })
	local filter = create("AudioFilter", prefix .. "Filter", parent, {
		FilterType = Enum.AudioFilterType.Lowpass24dB,
		Frequency = FILTER_OPEN_LOW_HZ,
		Q = FILTER_Q,
		Bypass = true,
	})
	local pitch = create("AudioPitchShifter", prefix .. "Pitch", parent, { Pitch = 1 })
	local fxSend = create("AudioFader", prefix .. "FxSend", parent, { Volume = 0 })
	local reverb = create("AudioReverb", prefix .. "Reverb", parent, {
		DecayTime = REVERB_DECAY_SECONDS,
		DryLevel = 0,
		WetLevel = FX_WET_LEVEL_DB,
	})
	local reverbOut = create("AudioFader", prefix .. "ReverbOut", parent, { Volume = 0 })
	local echo = create("AudioEcho", prefix .. "Echo", parent, {
		DelayTime = ECHO_DELAY_SECONDS,
		DryLevel = 0,
		WetLevel = FX_WET_LEVEL_DB,
		Feedback = ECHO_FEEDBACK,
	})
	local echoOut = create("AudioFader", prefix .. "EchoOut", parent, { Volume = 0 })
	local distortion = create("AudioDistortion", prefix .. "Dist", parent, { Level = DISTORTION_LEVEL })
	local distortionOut = create("AudioFader", prefix .. "DistOut", parent, { Volume = 0 })
	local crossfaderSend = create("AudioFader", prefix .. "XF", parent, { Volume = if index == 1 then 1 else 0 })

	wire(parent, player, "Output", trim, "Input")
	wire(parent, trim, "Output", eq, "Input")
	wire(parent, eq, "Output", filter, "Input")
	wire(parent, filter, "Output", pitch, "Input")
	wire(parent, pitch, "Output", crossfaderSend, "Input")
	wire(parent, pitch, "Output", fxSend, "Input")
	wire(parent, fxSend, "Output", reverb, "Input")
	wire(parent, reverb, "Output", reverbOut, "Input")
	wire(parent, reverbOut, "Output", crossfaderSend, "Input")
	wire(parent, fxSend, "Output", echo, "Input")
	wire(parent, echo, "Output", echoOut, "Input")
	wire(parent, echoOut, "Output", crossfaderSend, "Input")
	wire(parent, fxSend, "Output", distortion, "Input")
	wire(parent, distortion, "Output", distortionOut, "Input")
	wire(parent, distortionOut, "Output", crossfaderSend, "Input")
	wire(parent, crossfaderSend, "Output", masterInput, "Input")

	return {
		index = index,
		track = nil,
		isPlaying = false,
		looping = false,
		loopStart = nil,
		loopEnd = nil,
		loopBeats = nil,
		pausePosition = nil,
		player = player,
		trimFader = trim,
		eq = eq,
		filter = filter,
		filterValue = 0,
		pitch = pitch,
		tempo = 1,
		nudge = 0,
		synced = false,
		fxSend = fxSend,
		reverbOut = reverbOut,
		echoOut = echoOut,
		distOut = distortionOut,
		xfaderSend = crossfaderSend,
	}
end

local function resolveTrackNames()
	task.spawn(function()
		for _, track in DJSystem.Library do
			if not track.name then
				local numericId = tonumber(string.match(track.id, "%d+"))
				if numericId then
					local ok, info = pcall(function()
						return MarketplaceService:GetProductInfo(numericId)
					end)
					track.name = if ok and info and info.Name then info.Name else "Track " .. numericId
				else
					track.name = "Unknown Track"
				end
			end
		end
		DJSystem.NamesResolved = true
		log("Track names resolved.")
	end)
end

local function updateFxSend(deck, fx)
	deck.fxSend.Volume = if fx.reverb or fx.echo or fx.distortion then 1 else 0
end

local function otherIndex(index: number): number
	return if index == 1 then 2 else 1
end

local function applyTempo(deck, tempo: number)
	deck.tempo = math.clamp(tempo, 1 - Config.TempoRange, 1 + Config.TempoRange)
	local speed = deck.tempo * (1 + deck.nudge * Config.NudgeAmount)
	deck.player.PlaybackSpeed = speed
	deck.pitch.Pitch = 1 / speed
end

local function effectiveBpm(deck): number?
	local track = deck.track
	if not track or not track.bpm or track.bpm <= 0 then
		return nil
	end
	return track.bpm * deck.tempo
end

local function beatPhase(deck): number?
	local track = deck.track
	if not track or not track.grid or not track.bpm or track.bpm <= 0 then
		return nil
	end
	return ((deck.player.TimePosition - track.grid) / (60 / track.bpm)) % 1
end

local function syncRatio(deck, master): number?
	local target = effectiveBpm(master)
	local track = deck.track
	if not target or not track or not track.bpm or track.bpm <= 0 then
		return nil
	end
	local ratio = target / track.bpm
	while ratio > 1.5 do
		ratio /= 2
	end
	while ratio < 0.75 do
		ratio *= 2
	end
	if math.abs(ratio - 1) > Config.TempoRange then
		return nil
	end
	return ratio
end

local function alignPhase(index: number)
	local deck, master = decks[index], decks[otherIndex(index)]
	if not deck.isPlaying or not master.isPlaying then
		return
	end
	local mine, theirs = beatPhase(deck), beatPhase(master)
	if not mine or not theirs then
		return
	end
	local delta = ((theirs - mine + 0.5) % 1) - 0.5
	deck.player.TimePosition += delta * (60 / deck.track.bpm)
end

function DJSystem.Init(parent: Instance)
	output = create("AudioDeviceOutput", "DJ_Output", parent)
	local roomFilter = create("AudioFilter", "DJ_RoomFilter", parent, {
		FilterType = Enum.AudioFilterType.Lowpass24dB,
		Frequency = FILTER_OPEN_LOW_HZ,
		Q = ROOM_FILTER_Q,
		Bypass = true,
	})
	local roomFader = create("AudioFader", "DJ_RoomFader", parent, { Volume = DJConfig.MusicVolume })
	wire(parent, roomFilter, "Output", roomFader, "Input")
	wire(parent, roomFader, "Output", output, "Input")
	local masterBus = create("AudioFader", "DJ_MasterBus", parent, { Volume = 1 })
	local duck = create("AudioCompressor", "DJ_Duck", parent, DJConfig.Mic.Duck)
	duck.Bypass = true
	wire(parent, masterBus, "Output", duck, "Input")
	wire(parent, duck, "Output", roomFilter, "Input")
	DJMic.start(parent, output, duck)
	masterInput = masterBus
	decks[1] = buildDeck(1, parent)
	decks[2] = buildDeck(2, parent)
	resolveTrackNames()
	return DJSystem
end

function DJSystem.SetBoothHolder(player: Player?, hasFullLights: boolean)
	boothHolder = player
	holderHasFullLights = hasFullLights
end

function DJSystem.HolderHasFullLights(): boolean
	return holderHasFullLights
end

function DJSystem.GetBoothHolder(): Player?
	return boothHolder
end

function DJSystem.IndexForAsset(assetId: string): number?
	return indexByAsset[assetId]
end

function DJSystem.IsLibraryAsset(assetId: string): boolean
	return indexByAsset[assetId] ~= nil
end

function DJSystem.ResolveCrates()
	local resolved = {}
	for _, crate in DJSystem.PresetCrates do
		local indices = {}
		for index, track in DJSystem.Library do
			if track.label == crate.label then
				table.insert(indices, index)
			end
		end
		table.insert(resolved, { name = crate.name, indices = indices })
	end
	return resolved
end

function DJSystem.ResolveCustomCrates(customList)
	local resolved = {}
	for _, crate in customList do
		local indices = {}
		for _, assetId in crate.trackIds do
			local index = indexByAsset[assetId]
			if index then
				table.insert(indices, index)
			end
		end
		table.insert(resolved, { name = crate.name, indices = indices, custom = true })
	end
	return resolved
end

function DJSystem.GetTrack(index: number)
	return decks[index].track
end

function DJSystem.LoadTrack(index: number, track)
	local deck = decks[index]
	local wasPlaying = deck.isPlaying
	deck.track = track
	deck.player.AssetId = track.id
	deck.looping = false
	deck.loopStart = nil
	deck.loopEnd = nil
	deck.loopBeats = nil
	deck.pausePosition = nil
	deck.player.TimePosition = 0
	deck.synced = false
	glideTokens[index] += 1
	applyTempo(deck, 1)
	if wasPlaying then
		deck.player:Play()
		deck.isPlaying = true
	else
		deck.player:Stop()
		deck.isPlaying = false
	end
end

function DJSystem.Play(index: number)
	local deck = decks[index]
	if deck.pausePosition and deck.pausePosition > 0 then
		deck.player:Play()
		deck.player.TimePosition = deck.pausePosition
		deck.pausePosition = nil
	else
		local length = deck.player.TimeLength
		if length > 0 and deck.player.TimePosition >= length - SEEK_END_MARGIN_SECONDS then
			deck.player.TimePosition = 0
		end
		deck.player:Play()
	end
	deck.isPlaying = true
	if deck.synced then
		alignPhase(index)
	end
end

function DJSystem.Pause(index: number)
	local deck = decks[index]
	deck.pausePosition = deck.player.TimePosition
	deck.player:Stop()
	deck.isPlaying = false
end

function DJSystem.CueTo(index: number, seconds: number)
	decks[index].player.TimePosition = seconds
end

function DJSystem.SeekTo(index: number, seconds: number)
	local deck = decks[index]
	if not deck.track then
		return
	end
	seconds = math.clamp(seconds, 0, math.max(0, deck.player.TimeLength - SEEK_END_MARGIN_SECONDS))
	deck.player.TimePosition = seconds
	if not deck.isPlaying then
		deck.pausePosition = seconds
	end
end

function DJSystem.SetMasterGain(decibels: number)
	masterInput.Volume = 10 ^ (decibels / 20)
end

function DJSystem.SetDeckVolume(index: number, volume: number)
	decks[index].trimFader.Volume = math.clamp(volume, 0, Config.MaxVolume)
end

function DJSystem.SetEQ(index: number, lo: number, mid: number, hi: number)
	local eq = decks[index].eq
	local state = eqState[index]
	state.lo = lo
	state.mid = mid
	state.hi = hi
	if not state.loKilled then
		eq.LowGain = clampEq(lo)
	end
	if not state.midKilled then
		eq.MidGain = clampEq(mid)
	end
	if not state.hiKilled then
		eq.HighGain = clampEq(hi)
	end
end

local function toggleKill(index: number, killedKey: string, valueKey: string, gainProperty: string)
	local state = eqState[index]
	state[killedKey] = not state[killedKey]
	decks[index].eq[gainProperty] = if state[killedKey] then -Config.EqRangeDb else clampEq(state[valueKey])
	return state[killedKey]
end

function DJSystem.ToggleKillLow(index: number)
	return toggleKill(index, "loKilled", "lo", "LowGain")
end

function DJSystem.ToggleKillMid(index: number)
	return toggleKill(index, "midKilled", "mid", "MidGain")
end

function DJSystem.ToggleKillHigh(index: number)
	return toggleKill(index, "hiKilled", "hi", "HighGain")
end

function DJSystem.FlatEQ(index: number)
	local state = eqState[index]
	state.lo, state.mid, state.hi = 0, 0, 0
	state.loKilled, state.midKilled, state.hiKilled = false, false, false
	local eq = decks[index].eq
	eq.LowGain, eq.MidGain, eq.HighGain = 0, 0, 0
end

function DJSystem.SetFilter(index: number, value: number)
	local deck = decks[index]
	value = math.clamp(value, -1, 1)
	deck.filterValue = value
	local filter = deck.filter
	local amount = (math.abs(value) - FILTER_DEADZONE) / (1 - FILTER_DEADZONE)
	if amount <= 0 then
		filter.Bypass = true
		return
	end
	if value < 0 then
		filter.FilterType = Enum.AudioFilterType.Lowpass24dB
		filter.Frequency = FILTER_OPEN_LOW_HZ * (FILTER_LOWPASS_MIN_HZ / FILTER_OPEN_LOW_HZ) ^ amount
	else
		filter.FilterType = Enum.AudioFilterType.Highpass24dB
		filter.Frequency = FILTER_OPEN_HIGH_HZ * (FILTER_HIGHPASS_MAX_HZ / FILTER_OPEN_HIGH_HZ) ^ amount
	end
	filter.Bypass = false
end

function DJSystem.SetTempo(index: number, tempo: number)
	local deck = decks[index]
	glideTokens[index] += 1
	deck.synced = false
	applyTempo(deck, tempo)
end

function DJSystem.Sync(index: number): boolean
	local deck, master = decks[index], decks[otherIndex(index)]
	local ratio = syncRatio(deck, master)
	if not ratio then
		return false
	end
	glideTokens[index] += 1
	deck.synced = true
	master.synced = false
	applyTempo(deck, ratio)
	alignPhase(index)
	return true
end

function DJSystem.Nudge(index: number, direction: number)
	local deck = decks[index]
	deck.nudge = math.clamp(math.round(direction), -1, 1)
	applyTempo(deck, deck.tempo)
end

function DJSystem.ToggleSync(index: number): boolean
	local deck = decks[index]
	if deck.synced then
		deck.synced = false
		return false
	end
	return DJSystem.Sync(index)
end

function DJSystem.GlideTempo(index: number, target: number, seconds: number)
	local deck = decks[index]
	glideTokens[index] += 1
	local token = glideTokens[index]
	deck.synced = false
	local start = deck.tempo
	task.spawn(function()
		for step = 1, GLIDE_STEPS do
			task.wait(seconds / GLIDE_STEPS)
			if glideTokens[index] ~= token then
				return
			end
			applyTempo(deck, start + (target - start) * (step / GLIDE_STEPS))
		end
	end)
end

function DJSystem.GetBeatAnchor(index: number): number?
	local deck = decks[index]
	local phase = beatPhase(deck)
	local bpm = effectiveBpm(deck)
	if not deck.isPlaying or not phase or not bpm then
		return nil
	end
	return workspace:GetServerTimeNow() - phase * (60 / bpm)
end

function DJSystem.SetCrossfader(position: number)
	position = math.clamp(position, 0, 1)
	local volume1, volume2
	if position <= CROSSFADER_CUTOFF then
		volume1, volume2 = 1, 0
	elseif position >= 1 - CROSSFADER_CUTOFF then
		volume1, volume2 = 0, 1
	elseif CROSSFADE_CURVE == "equal_power" then
		volume1 = math.cos(position * math.pi * 0.5)
		volume2 = math.cos((1 - position) * math.pi * 0.5)
	else
		volume1, volume2 = 1 - position, position
	end
	decks[1].xfaderSend.Volume = volume1
	decks[2].xfaderSend.Volume = volume2
	return volume1, volume2
end

function DJSystem.GetCrossfaderPos(): number
	return math.acos(math.clamp(decks[1].xfaderSend.Volume, 0, 1)) / (math.pi * 0.5)
end

function DJSystem.CrossfadeOver(beats: number, fromDeck: number)
	local track = decks[fromDeck].track
	if not track then
		return
	end
	crossfadeToken += 1
	local token = crossfadeToken
	local interval = (60 / (effectiveBpm(decks[fromDeck]) or track.bpm)) * beats / CROSSFADE_STEPS
	local startPosition = if fromDeck == 1 then 0 else 1
	local endPosition = 1 - startPosition
	task.spawn(function()
		for step = 1, CROSSFADE_STEPS do
			if crossfadeToken ~= token then
				return
			end
			DJSystem.SetCrossfader(startPosition + (endPosition - startPosition) * (step / CROSSFADE_STEPS))
			task.wait(interval)
		end
		if crossfadeToken == token then
			DJSystem.SetCrossfader(endPosition)
		end
	end)
end

function DJSystem.CancelCrossfade()
	crossfadeToken += 1
end

function DJSystem.ToggleReverb(index: number)
	local deck, fx = decks[index], fxState[index]
	fx.reverb = not fx.reverb
	updateFxSend(deck, fx)
	deck.reverbOut.Volume = if fx.reverb then 1 else 0
	return fx.reverb
end

function DJSystem.ToggleEcho(index: number)
	local deck, fx = decks[index], fxState[index]
	fx.echo = not fx.echo
	updateFxSend(deck, fx)
	deck.echoOut.Volume = if fx.echo then 1 else 0
	return fx.echo
end

function DJSystem.SetEcho(index: number, level: number)
	local deck, fx = decks[index], fxState[index]
	fx.echo = level > 0
	updateFxSend(deck, fx)
	deck.echoOut.Volume = level
end

function DJSystem.ToggleDistortion(index: number)
	local deck, fx = decks[index], fxState[index]
	fx.distortion = not fx.distortion
	updateFxSend(deck, fx)
	deck.distOut.Volume = if fx.distortion then 1 else 0
	return fx.distortion
end

function DJSystem.SetBeatLoop(index: number, beats: number)
	local deck = decks[index]
	if not deck.track then
		return
	end
	local bpm = deck.track.bpm
	if not bpm or bpm <= 0 then
		return
	end
	local beatLength = 60 / bpm
	local loopStart = deck.player.TimePosition
	if deck.track.grid then
		loopStart = deck.track.grid + math.round((loopStart - deck.track.grid) / beatLength) * beatLength
	end
	deck.loopStart = loopStart
	deck.loopEnd = loopStart + beats * beatLength
	deck.loopBeats = beats
	deck.looping = true
end

function DJSystem.ClearLoop(index: number)
	local deck = decks[index]
	deck.looping = false
	deck.loopStart = nil
	deck.loopEnd = nil
	deck.loopBeats = nil
end

function DJSystem.ResetDeck(index: number)
	local deck, fx = decks[index], fxState[index]
	DJSystem.FlatEQ(index)
	DJSystem.SetFilter(index, 0)
	DJSystem.Nudge(index, 0)
	DJSystem.ClearLoop(index)
	DJSystem.SetDeckVolume(index, Config.DefaultVolume)
	deck.synced = false
	fx.reverb, fx.echo, fx.distortion = false, false, false
	updateFxSend(deck, fx)
	deck.reverbOut.Volume, deck.echoOut.Volume, deck.distOut.Volume = 0, 0, 0
end

function DJSystem.Tick()
	for index, deck in decks do
		if deck.synced then
			local master = decks[otherIndex(index)]
			local ratio = if master.isPlaying then syncRatio(deck, master) else nil
			if ratio and math.abs(ratio - deck.tempo) > TEMPO_FOLLOW_EPSILON then
				applyTempo(deck, ratio)
			end
		end
		if deck.looping and deck.isPlaying and deck.loopEnd then
			if deck.player.TimePosition >= deck.loopEnd - LOOP_SNAP_SECONDS then
				deck.player.TimePosition = deck.loopStart
			end
		end
		if deck.isPlaying and not deck.looping and deck.track then
			local length = deck.player.TimeLength
			if length > 0 and deck.player.TimePosition >= length - TRACK_END_MARGIN_SECONDS then
				deck.isPlaying = false
				deck.pausePosition = nil
			end
		end
	end
end

function DJSystem.GetState(index: number)
	local deck = decks[index]
	local eq = eqState[index]
	local fx = fxState[index]
	local track = deck.track
	local length = deck.player.TimeLength
	return {
		isPlaying = deck.isPlaying,
		trackName = if track then track.name or ("Track " .. tostring(string.match(track.id, "%d+"))) else nil,
		trackKey = if track then track.key else nil,
		bpm = effectiveBpm(deck),
		baseBpm = if track then track.bpm else nil,
		tempo = deck.tempo,
		synced = deck.synced,
		hasGrid = track ~= nil and track.grid ~= nil,
		filter = deck.filterValue,
		timePosition = deck.player.TimePosition,
		pausedAt = deck.pausePosition,
		duration = if length > 0 then length else nil,
		looping = deck.looping,
		loopBeats = deck.loopBeats,
		eqLo = eq.lo,
		eqMid = eq.mid,
		eqHi = eq.hi,
		loKilled = eq.loKilled,
		midKilled = eq.midKilled,
		hiKilled = eq.hiKilled,
		fxReverb = fx.reverb,
		fxEcho = fx.echo,
		fxDistortion = fx.distortion,
		volume = deck.trimFader.Volume,
	}
end

return DJSystem

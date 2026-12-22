local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config.DJ).AutoDJ
local DebugConfig = require(ReplicatedStorage.Config.Debug)

local TRANSITION_SETTLE_SECONDS = 0.3
local BPM_WEIGHT = 0.6
local KEY_WEIGHT = 0.4
local UNKNOWN_SCORE = 0.3
local PICK_JITTER = 0.05
local BPM_FALLOFF = 16

local AutoDJ = {}

local DJSystem = nil
local session = 0
local state = {
	running = false,
	activeDeck = 1,
	incomingDeck = 2,
	currentTrack = nil,
	currentIndex = nil,
	nextTrack = nil,
	nextIndex = nil,
	played = {},
	recent = {},
	watcher = nil,
	transitioning = false,
}

local function log(message: string)
	if DebugConfig.Logging then
		print("[DJ] AutoDJ " .. message)
	end
end

local function markPlayed(index: number?)
	if not index then
		return
	end
	state.played[index] = true
	table.insert(state.recent, index)
	while #state.recent > Config.RecentTrackBlockCount do
		table.remove(state.recent, 1)
	end
end

local function parseCamelot(key: any)
	if type(key) ~= "string" then
		return nil
	end
	local number, letter = string.match(key, "^(%d+)([ABab])$")
	if not number then
		return nil
	end
	return { number = tonumber(number), letter = string.upper(letter) }
end

local function keyScore(a, b): number
	local keyA, keyB = parseCamelot(a), parseCamelot(b)
	if not keyA or not keyB then
		return UNKNOWN_SCORE
	end
	if keyA.number == keyB.number then
		return if keyA.letter == keyB.letter then 1 else 0.8
	end
	local distance = math.abs(keyA.number - keyB.number)
	distance = math.min(distance, 12 - distance)
	if keyA.letter == keyB.letter then
		if distance == 1 then
			return 0.8
		elseif distance == 2 then
			return 0.4
		end
	end
	return 0.1
end

local function bpmScore(a: number?, b: number?): number
	if not a or not b or a <= 0 or b <= 0 then
		return UNKNOWN_SCORE
	end
	local high, low = math.max(a, b), math.min(a, b)
	while high / low > 1.5 do
		high /= 2
	end
	return math.clamp(1 - math.abs(high - low) / BPM_FALLOFF, 0, 1)
end

local function similarity(candidate, reference): number
	if not reference then
		return math.random()
	end
	return bpmScore(candidate.bpm, reference.bpm) * BPM_WEIGHT + keyScore(candidate.key, reference.key) * KEY_WEIGHT
end

local function pickNext(reference)
	local library = DJSystem.Library
	local function best(excludeRecent: boolean)
		local bestIndex, bestScore = nil, -math.huge
		for index, track in library do
			local eligible = not state.played[index] and not (excludeRecent and table.find(state.recent, index) ~= nil)
			if eligible then
				local score = similarity(track, reference) + math.random() * PICK_JITTER
				if score > bestScore then
					bestScore = score
					bestIndex = index
				end
			end
		end
		return bestIndex
	end

	local index = best(true)
	if not index then
		state.played = {}
		index = best(true)
	end
	if not index then
		index = best(false)
	end
	return index, if index then library[index] else nil
end

local function currentBpm(): number
	return if state.currentTrack and state.currentTrack.bpm then state.currentTrack.bpm else Config.FallbackBpm
end

local function prepareNext()
	local index, track = pickNext(state.currentTrack)
	if not track then
		return
	end
	state.nextTrack = track
	state.nextIndex = index
	DJSystem.LoadTrack(state.incomingDeck, track)
	DJSystem.CueTo(state.incomingDeck, 0)
	log("cued " .. (track.name or track.id) .. " on deck " .. state.incomingDeck)
end

local function stopWatcher()
	if state.watcher then
		state.watcher:Disconnect()
		state.watcher = nil
	end
end

local startWatcher

local function beginTransition()
	if state.transitioning then
		return
	end
	state.transitioning = true
	local outgoing = state.activeDeck
	local incoming = state.incomingDeck
	local mySession = session
	local outgoingTrack = DJSystem.GetTrack(outgoing)

	DJSystem.CueTo(incoming, 0)
	DJSystem.Sync(incoming)
	DJSystem.Play(incoming)
	DJSystem.CrossfadeOver(Config.CrossfadeBeats, outgoing)

	local outgoingBpm = DJSystem.GetState(outgoing).bpm or currentBpm()
	task.delay((60 / outgoingBpm) * Config.CrossfadeBeats + TRANSITION_SETTLE_SECONDS, function()
		if DJSystem.GetTrack(outgoing) == outgoingTrack then
			DJSystem.Pause(outgoing)
		end
		if session ~= mySession then
			return
		end
		state.activeDeck = incoming
		state.incomingDeck = outgoing
		local incomingTrack = DJSystem.GetTrack(incoming)
		if incomingTrack and incomingTrack.bpm then
			DJSystem.GlideTempo(incoming, 1, (60 / incomingTrack.bpm) * Config.TempoReturnBeats)
		end
		state.currentTrack = state.nextTrack
		state.currentIndex = state.nextIndex
		markPlayed(state.currentIndex)
		state.nextTrack = nil
		state.nextIndex = nil
		state.transitioning = false
		if state.running then
			prepareNext()
			startWatcher()
		end
	end)
end

startWatcher = function()
	stopWatcher()
	state.watcher = RunService.Heartbeat:Connect(function()
		if not state.running or state.transitioning then
			return
		end
		local deckState = DJSystem.GetState(state.activeDeck)
		local duration = deckState.duration
		if not duration then
			return
		end
		if deckState.timePosition >= duration - (60 / currentBpm()) * Config.FadeLeadBeats then
			stopWatcher()
			beginTransition()
		end
	end)
end

local function begin(djSystem)
	DJSystem = djSystem
	session += 1
	state.running = true
	state.transitioning = false
end

function AutoDJ.Start(djSystem)
	local library = djSystem.Library
	if #library == 0 then
		warn("[DJ] AutoDJ library empty; cannot start.")
		return
	end
	begin(djSystem)
	state.activeDeck = 1
	state.incomingDeck = 2
	state.played = {}
	state.recent = {}
	state.nextTrack = nil
	state.nextIndex = nil
	state.currentTrack = library[1]
	state.currentIndex = 1
	markPlayed(1)

	DJSystem.LoadTrack(1, library[1])
	DJSystem.CueTo(1, 0)
	DJSystem.SetCrossfader(0)
	DJSystem.Play(1)
	log("started " .. (library[1].name or library[1].id))

	prepareNext()
	startWatcher()
end

function AutoDJ.Resume(djSystem)
	if #djSystem.Library == 0 then
		return
	end
	local adoptDeck = nil
	local audibleFirst = if djSystem.GetCrossfaderPos() < 0.5 then { 1, 2 } else { 2, 1 }
	for _, index in audibleFirst do
		local deckState = djSystem.GetState(index)
		if deckState.isPlaying and deckState.timePosition > 0 then
			adoptDeck = index
			break
		end
	end
	if not adoptDeck then
		AutoDJ.Start(djSystem)
		return
	end

	begin(djSystem)
	local track = DJSystem.GetTrack(adoptDeck)
	local index = DJSystem.IndexForAsset(track.id)
	state.activeDeck = adoptDeck
	state.incomingDeck = if adoptDeck == 1 then 2 else 1
	state.currentTrack = track
	state.currentIndex = index
	markPlayed(index)
	DJSystem.SetCrossfader(if adoptDeck == 1 then 0 else 1)
	DJSystem.GlideTempo(adoptDeck, 1, (60 / currentBpm()) * Config.TempoReturnBeats)
	log("resumed; letting " .. (track.name or track.id) .. " finish")

	prepareNext()
	startWatcher()
end

function AutoDJ.Stop()
	session += 1
	state.running = false
	state.transitioning = false
	stopWatcher()
	log("stopped")
end

return AutoDJ

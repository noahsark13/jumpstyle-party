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

AutoDJ.OnPickPlayed = nil :: ((Player, number) -> ())?
AutoDJ.WaitingRequest = nil :: (() -> (number?, Player?))?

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
	nextPicker = nil,
	request = nil,
	startedAt = 0,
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

local function cueNext(index: number, picker: Player?)
	local track = DJSystem.Library[index]
	state.nextTrack = track
	state.nextIndex = index
	state.nextPicker = picker
	DJSystem.LoadTrack(state.incomingDeck, track)
	DJSystem.CueTo(state.incomingDeck, 0)
	log("cued " .. (track.name or track.id) .. " on deck " .. state.incomingDeck)
end

local function prepareNext()
	local request = state.request
	state.request = nil
	if request then
		cueNext(request.index, request.picker)
		return
	end
	if AutoDJ.WaitingRequest then
		local wanted, asker = AutoDJ.WaitingRequest()
		if wanted then
			cueNext(wanted, asker)
			return
		end
	end
	local index = pickNext(state.currentTrack)
	if index then
		cueNext(index, nil)
	end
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
	if state.nextPicker and AutoDJ.OnPickPlayed then
		AutoDJ.OnPickPlayed(state.nextPicker, state.nextIndex)
	end

	DJSystem.CueTo(incoming, 0)
	DJSystem.Sync(incoming)
	DJSystem.Play(incoming)
	DJSystem.CrossfadeOver(Config.CrossfadeBeats, outgoing)

	local outgoingBpm = DJSystem.GetState(outgoing).bpm or currentBpm()
	task.delay((60 / outgoingBpm) * Config.CrossfadeBeats + TRANSITION_SETTLE_SECONDS, function()
		local reclaimed = session ~= mySession and state.running and state.activeDeck == outgoing
		if not reclaimed and DJSystem.GetTrack(outgoing) == outgoingTrack then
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
		state.nextPicker = nil
		state.startedAt = os.clock()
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
	state.nextPicker = nil
	state.request = nil
	state.startedAt = os.clock()
end

function AutoDJ.Queue(index: number, picker: Player)
	if not state.running then
		return
	end
	if state.transitioning then
		if index ~= state.nextIndex then
			state.request = { index = index, picker = picker }
		end
	elseif index ~= state.currentIndex then
		cueNext(index, picker)
	end
end

function AutoDJ.CueRequest()
	if state.running and not state.transitioning and not state.nextPicker then
		prepareNext()
	end
end

function AutoDJ.ClearQueue()
	if not state.running then
		return
	end
	state.request = nil
	if not state.transitioning and state.nextPicker then
		prepareNext()
	end
end

function AutoDJ.MixNow(leastSeconds: number)
	if not state.running or state.transitioning or not state.nextTrack then
		return
	end
	if os.clock() - state.startedAt < leastSeconds or not DJSystem.GetState(state.incomingDeck).duration then
		return
	end
	stopWatcher()
	beginTransition()
end

function AutoDJ.GetStatus()
	local request = state.request
	return {
		deck = if state.transitioning then state.incomingDeck else state.activeDeck,
		current = if state.transitioning then state.nextIndex else state.currentIndex,
		next = if request then request.index elseif state.transitioning then nil else state.nextIndex,
		picked = request ~= nil or (not state.transitioning and state.nextPicker ~= nil),
		mixing = state.transitioning,
		playedSeconds = if state.transitioning then 0 else os.clock() - state.startedAt,
	}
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
	local index = if state.currentTrack then pickNext(state.currentTrack) else 1
	local track = library[index]
	state.nextTrack = nil
	state.nextIndex = nil
	state.currentTrack = track
	state.currentIndex = index
	markPlayed(index)

	DJSystem.LoadTrack(1, track)
	DJSystem.CueTo(1, 0)
	DJSystem.SetCrossfader(0)
	DJSystem.Play(1)
	log("started " .. (track.name or track.id))

	prepareNext()
	startWatcher()
end

local function findUnfinishedDeck(djSystem): number?
	local audibleFirst = if djSystem.GetCrossfaderPos() < 0.5 then { 1, 2 } else { 2, 1 }
	for _, index in audibleFirst do
		if djSystem.GetState(index).isPlaying then
			return index
		end
	end
	for _, index in audibleFirst do
		local pausedAt = djSystem.GetState(index).pausedAt
		if djSystem.GetTrack(index) and pausedAt and pausedAt > 0 then
			return index
		end
	end
	return nil
end

function AutoDJ.Resume(djSystem)
	if #djSystem.Library == 0 then
		return
	end
	local adoptDeck = findUnfinishedDeck(djSystem)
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
	if DJSystem.GetState(state.incomingDeck).isPlaying then
		DJSystem.Pause(state.incomingDeck)
	end
	if not DJSystem.GetState(adoptDeck).isPlaying then
		DJSystem.Play(adoptDeck)
	end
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

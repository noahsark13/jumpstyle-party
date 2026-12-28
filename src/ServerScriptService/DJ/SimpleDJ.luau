local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AutoDJ = require(script.Parent.AutoDJ)
local DJConfig = require(ReplicatedStorage.Config.DJ)
local DJSystem = require(script.Parent.DJSystem)

local Config = DJConfig.Simple
local DECKS = { 1, 2 }

local SimpleDJ = {}

local tone = { bass = 0, treble = 0 }
local volume = 0
local sweep = { on = false, phase = 0, depth = 0 }
local echoing = false
local sweeping: RBXScriptConnection? = nil
local lastQueueAt = 0

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function onBothDecks(change: (number) -> ())
	for _, deck in DECKS do
		change(deck)
	end
end

local function beatsToSeconds(beats: number): number
	local bpm = DJSystem.GetState(AutoDJ.GetStatus().deck).bpm or DJConfig.AutoDJ.FallbackBpm
	return beats * 60 / bpm
end

local function applyTone()
	onBothDecks(function(deck)
		DJSystem.SetEQ(deck, tone.bass, 0, tone.treble)
	end)
end

local function setVolume(decibels: number)
	volume = math.clamp(decibels, Config.QuietestDb, Config.LoudestDb)
	DJSystem.SetMasterGain(volume)
end

local function setFilter(value: number)
	onBothDecks(function(deck)
		DJSystem.SetFilter(deck, value)
	end)
end

local function setEcho(level: number)
	onBothDecks(function(deck)
		DJSystem.SetEcho(deck, level)
	end)
end

local function endSweep()
	if sweeping then
		sweeping:Disconnect()
		sweeping = nil
	end
	sweep.on, sweep.phase, sweep.depth = false, 0, 0
	setFilter(0)
end

local function stepSweep(dt: number)
	local fade = dt / Config.SweepFadeSeconds
	sweep.depth = math.clamp(sweep.depth + (if sweep.on then fade else -fade), 0, 1)
	if sweep.depth <= 0 then
		endSweep()
		return
	end
	sweep.phase = (sweep.phase + dt / beatsToSeconds(Config.SweepBeats)) % 1
	setFilter(-Config.SweepDepth * sweep.depth * math.sin(math.pi * sweep.phase))
end

local actions = {
	QueueSong = function(player, args)
		local now = os.clock()
		if now - lastQueueAt < Config.QueueSpamGuardSeconds then
			return
		end
		if isFiniteNumber(args.trackIndex) and DJSystem.Library[args.trackIndex] then
			lastQueueAt = now
			AutoDJ.Queue(args.trackIndex, player)
		end
	end,
	ClearQueue = function()
		AutoDJ.ClearQueue()
	end,
	MixNow = function()
		AutoDJ.MixNow(Config.LeastSongSeconds)
	end,
	SetTone = function(_, args)
		if isFiniteNumber(args.bass) and isFiniteNumber(args.treble) then
			tone.bass = math.clamp(args.bass, -Config.ToneRangeDb, Config.ToneRangeDb)
			tone.treble = math.clamp(args.treble, -Config.ToneRangeDb, Config.ToneRangeDb)
			applyTone()
		end
	end,
	SetVolume = function(_, args)
		if isFiniteNumber(args.volume) then
			setVolume(args.volume)
		end
	end,
	Sweep = function()
		sweep.on = not sweep.on
		if sweep.on and not sweeping then
			sweeping = RunService.Heartbeat:Connect(stepSweep)
		end
	end,
	Echo = function()
		echoing = not echoing
		setEcho(if echoing then Config.EchoLevel else 0)
	end,
}

function SimpleDJ.Handle(player: Player, args: any)
	local action = actions[args.action]
	if action then
		action(player, args)
	end
end

function SimpleDJ.Stop()
	endSweep()
	echoing = false
	tone.bass, tone.treble = 0, 0
	setVolume(0)
	onBothDecks(DJSystem.FlatEQ)
	setEcho(0)
end

function SimpleDJ.GetState()
	local status = AutoDJ.GetStatus()
	return {
		deck = status.deck,
		current = status.current,
		next = status.next,
		picked = status.picked,
		mixing = status.mixing,
		mixIn = math.max(0, Config.LeastSongSeconds - status.playedSeconds),
		volume = volume,
		bass = tone.bass,
		treble = tone.treble,
		sweeping = sweep.on,
		echoing = echoing,
	}
end

return SimpleDJ

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AutoDJ = require(script.Parent.AutoDJ)
local DJConfig = require(ReplicatedStorage.Config.DJ)
local DJSystem = require(script.Parent.DJSystem)

local Config = DJConfig.Simple
local DECKS = { 1, 2 }

local SimpleDJ = {}

local tone = { bass = 0, treble = 0 }
local sweep = { token = 0, endsAt = 0, readyAt = 0 }
local echo = { token = 0, endsAt = 0, readyAt = 0 }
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

local function begin(effect, beats: number): (boolean, number, number)
	local now = os.clock()
	if now < effect.readyAt then
		return false, 0, 0
	end
	local length = beatsToSeconds(beats)
	effect.token += 1
	effect.endsAt = now + length
	effect.readyAt = effect.endsAt + Config.EffectCooldownSeconds
	return true, effect.token, length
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
	Sweep = function()
		local started, token, length = begin(sweep, Config.SweepBeats)
		if not started then
			return
		end
		local startedAt = os.clock()
		task.spawn(function()
			while sweep.token == token do
				local progress = (os.clock() - startedAt) / length
				if progress >= 1 then
					setFilter(0)
					return
				end
				setFilter(-Config.SweepDepth * math.sin(math.pi * progress))
				task.wait()
			end
		end)
	end,
	Echo = function()
		local started, token, length = begin(echo, Config.EchoBeats)
		if not started then
			return
		end
		setEcho(Config.EchoLevel)
		task.delay(length, function()
			if echo.token == token then
				setEcho(0)
			end
		end)
	end,
}

function SimpleDJ.Handle(player: Player, args: any)
	local action = actions[args.action]
	if action then
		action(player, args)
	end
end

function SimpleDJ.Stop()
	sweep.token += 1
	echo.token += 1
	sweep.endsAt = 0
	echo.endsAt = 0
	tone.bass, tone.treble = 0, 0
	onBothDecks(DJSystem.FlatEQ)
	setFilter(0)
	setEcho(0)
end

function SimpleDJ.GetState()
	local now = os.clock()
	local status = AutoDJ.GetStatus()
	return {
		deck = status.deck,
		current = status.current,
		next = status.next,
		picked = status.picked,
		mixing = status.mixing,
		mixIn = math.max(0, Config.LeastSongSeconds - status.playedSeconds),
		bass = tone.bass,
		treble = tone.treble,
		sweeping = now < sweep.endsAt,
		sweepIn = math.max(0, sweep.readyAt - now),
		echoing = now < echo.endsAt,
		echoIn = math.max(0, echo.readyAt - now),
	}
end

return SimpleDJ

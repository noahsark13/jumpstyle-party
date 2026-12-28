local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoothTheme = require(script.Parent:WaitForChild("BoothTheme"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).Simple
local CrateBrowser = require(script.Parent:WaitForChild("CrateBrowser"))
local Slider = require(script.Parent:WaitForChild("Slider"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local actionRemote = remotes:WaitForChild("DJ_Action")
local stateSync = remotes:WaitForChild("DJ_StateSync")

local SNAP_DB = 0.3

local gui = script.Parent
local frame = gui:WaitForChild("SimpleWindow")
local nowPlaying = frame:WaitForChild("NowPlaying")
local upNext = frame:WaitForChild("UpNext")
local sound = frame:WaitForChild("Sound")
local mixButton = upNext:WaitForChild("MixBtn")
local clearButton = upNext:WaitForChild("ClearBtn")

local library = {}
local queueButtons: { [number]: TextButton } = {}
local tone = { bass = 0, treble = 0 }

local function fire(args)
	actionRemote:FireServer(args)
end

local function songName(index: number?): string
	local track = if index then library[index] else nil
	return if track then track.name or ("Track " .. index) else "Choosing a song"
end

local function songMeta(index: number?): string
	local track = if index then library[index] else nil
	if not track then
		return ""
	end
	local parts = {}
	if track.bpm then
		table.insert(parts, CrateBrowser.formatBpm(track.bpm))
	end
	if track.key then
		table.insert(parts, "Key " .. track.key)
	end
	return table.concat(parts, "  ·  ")
end

local function formatTime(seconds: number?): string
	local whole = math.max(0, math.floor(seconds or 0))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

CrateBrowser.new(frame:WaitForChild("TrackBrowser"), function(row, index, markPlayed)
	local button = row:WaitForChild("QueueBtn") :: TextButton
	queueButtons[index] = button
	button.Activated:Connect(function()
		fire({ action = "QueueSong", trackIndex = index })
		markPlayed()
	end)
end)

local function bindVolume()
	local label = sound:WaitForChild("Volume_Val")
	local function describe(decibels: number)
		label.Text = string.format("%d%%", math.round(10 ^ (decibels / 20) * 100))
	end
	local set, dragging = Slider.bind(
		sound:WaitForChild("Volume_Track"),
		Config.QuietestDb,
		Config.LoudestDb,
		function(value)
			local decibels = if math.abs(value) < SNAP_DB then 0 else value
			describe(decibels)
			fire({ action = "SetVolume", volume = decibels })
		end,
		0,
		sound:WaitForChild("Volume_Reset")
	)
	return function(value: number)
		if not dragging() then
			set(value)
			describe(value)
		end
	end
end

local function bindTone(name: string, key: string)
	local label = sound:WaitForChild(name .. "_Val")
	local function describe(value: number)
		label.Text = if value == 0 then "0" else string.format("%+.1f", value)
	end
	local set, dragging = Slider.bind(
		sound:WaitForChild(name .. "_Track"),
		-Config.ToneRangeDb,
		Config.ToneRangeDb,
		function(value)
			tone[key] = if math.abs(value) < SNAP_DB then 0 else value
			describe(tone[key])
			fire({ action = "SetTone", bass = tone.bass, treble = tone.treble })
		end,
		0,
		sound:WaitForChild(name .. "_Reset")
	)
	return function(value: number)
		if not dragging() then
			tone[key] = value
			set(value)
			describe(value)
		end
	end
end

local showVolume = bindVolume()
local showBass = bindTone("Bass", "bass")
local showTreble = bindTone("Treble", "treble")

local function showQueueButtons(state)
	for index, button in queueButtons do
		local isNext = index == state.next and state.picked
		local isPlaying = index == state.current
		BoothTheme.toggle(button, isNext)
		button.Text = if isPlaying then "PLAYING" elseif isNext then "NEXT" else "QUEUE"
		button.TextTransparency = if isPlaying then 0.5 else 0
	end
end

local function show(state, deck)
	nowPlaying.TrackName.Text = songName(state.current)
	nowPlaying.TrackMeta.Text = songMeta(state.current)
	nowPlaying.Timestamp.Text = formatTime(deck.timePosition) .. " / " .. formatTime(deck.duration)
	upNext.TrackName.Text = songName(state.next)
	upNext.TrackMeta.Text = songMeta(state.next)
	clearButton.Visible = state.picked

	local ready = not state.mixing and state.mixIn <= 0
	BoothTheme.toggle(mixButton, ready)
	mixButton.Text = if state.mixing then "MIXING" elseif ready then "MIX NOW" else "MIX IN " .. math.ceil(state.mixIn)

	showVolume(state.volume)
	showBass(state.bass)
	showTreble(state.treble)
	BoothTheme.toggle(sound.SweepBtn, state.sweeping)
	BoothTheme.toggle(sound.EchoBtn, state.echoing)
	showQueueButtons(state)
end

local function bindButton(button: TextButton, action: string)
	button.Activated:Connect(function()
		fire({ action = action })
	end)
end

bindButton(mixButton, "MixNow")
bindButton(clearButton, "ClearQueue")
bindButton(sound:WaitForChild("SweepBtn"), "Sweep")
bindButton(sound:WaitForChild("EchoBtn"), "Echo")
bindButton(frame:WaitForChild("TitleBar"):WaitForChild("ReleaseBtn"), "ReleaseBooth")

local function loadLibrary()
	local encoded = stateSync:GetAttribute("Library")
	if type(encoded) == "string" then
		library = HttpService:JSONDecode(encoded)
	end
end
stateSync:GetAttributeChangedSignal("Library"):Connect(loadLibrary)
loadLibrary()

stateSync.OnClientEvent:Connect(function(packet)
	if packet.simple and gui.Enabled and frame.Visible then
		show(packet.simple, if packet.simple.deck == 1 then packet.deck1 else packet.deck2)
	end
end)

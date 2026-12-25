local AssetService = game:GetService("AssetService")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")

local DeckConfig = require(RS:WaitForChild("Config"):WaitForChild("DJ")).Deck
local BoothTheme = require(script.Parent:WaitForChild("BoothTheme"))
local ClubAccent = require(RS:WaitForChild("Lighting"):WaitForChild("ClubAccent"))
local CrateBrowser = require(script.Parent:WaitForChild("CrateBrowser"))
local Slider = require(script.Parent:WaitForChild("Slider"))
local Waveforms = require(RS:WaitForChild("DJ"):WaitForChild("Waveforms"))
local Colors = BoothTheme.Colors
local remotes = RS:WaitForChild("Remotes")
local DJ_Action = remotes:WaitForChild("DJ_Action")
local DJ_StateSync = remotes:WaitForChild("DJ_StateSync")

local root = script.Parent:WaitForChild("Root")
local d1Panel = root:WaitForChild("Deck1")
local d2Panel = root:WaitForChild("Deck2")
local xfPanel = root:WaitForChild("CrossfaderPanel")

local djAudioFolder = workspace:WaitForChild("DJAudio", 30)

local function fire(args)
	DJ_Action:FireServer(args)
end
local deckState = { [1] = {}, [2] = {} }
local sliderSetters = {}

local isPointerPress = Slider.isPress
local isPointerMove = Slider.isMove
local tintReset = Slider.tintReset
local bindSlider = Slider.bind

local formatBpm = CrateBrowser.formatBpm
local browser = CrateBrowser.new(root:WaitForChild("TrackBrowser"), function(row, trackIndex, markPlayed)
	for deckIdx, name in { "LoadD1", "LoadD2" } do
		row:WaitForChild(name).MouseButton1Click:Connect(function()
			fire({ action = "LoadTrack", deck = deckIdx, trackIndex = trackIndex })
			markPlayed()
		end)
	end
end)

local eqLocal = {
	[1] = { hi = 0, mid = 0, lo = 0 },
	[2] = { hi = 0, mid = 0, lo = 0 },
}

local EQ_SNAP_DB = 0.5

local function formatDb(db: number): string
	if math.abs(db) < 0.05 then
		return "0"
	end
	return string.format("%+.1f", db)
end

local function sendEQ(deckIdx)
	local e = eqLocal[deckIdx]
	fire({ action = "SetEQ", deck = deckIdx, low = e.lo, mid = e.mid, high = e.hi })
end

local function bindEQSliders(panel, deckIdx)
	sliderSetters[deckIdx] = {}
	local bands = {
		{ row = "EQHi", key = "hi" },
		{ row = "EQMid", key = "mid" },
		{ row = "EQLo", key = "lo" },
	}
	for _, b in ipairs(bands) do
		local key = b.key
		local valLbl = panel:WaitForChild(b.row .. "_Val")
		local setV, isDragging = bindSlider(
			panel:WaitForChild(b.row .. "_Track"),
			-DeckConfig.EqRangeDb,
			DeckConfig.EqRangeDb,
			function(val)
				if math.abs(val) < EQ_SNAP_DB then
					val = 0
				end
				eqLocal[deckIdx][key] = val
				valLbl.Text = formatDb(val)
				sendEQ(deckIdx)
			end,
			0,
			panel:WaitForChild(b.row .. "_Reset")
		)
		local function setAll(val)
			setV(val)
			valLbl.Text = formatDb(val)
		end
		setAll(0)
		sliderSetters[deckIdx][key] = { set = setAll, dragging = isDragging }
	end
end

local function bindFXButtons(panel, deckIdx)
	local fxMap = {
		{ btn = "FXReverb", action = "ToggleReverb", key = "fxReverb" },
		{ btn = "FXEcho", action = "ToggleEcho", key = "fxEcho" },
		{ btn = "FXDist", action = "ToggleDistortion", key = "fxDistortion" },
	}
	for _, f in ipairs(fxMap) do
		local btn = panel:WaitForChild(f.btn)
		btn.MouseButton1Click:Connect(function()
			fire({ action = f.action, deck = deckIdx })
			BoothTheme.toggle(btn, not deckState[deckIdx][f.key])
		end)
	end
end

local function bindPlayBtn(panel, deckIdx)
	panel.PlayBtn.MouseButton1Click:Connect(function()
		local s = deckState[deckIdx]
		if s.isPlaying then
			fire({ action = "Pause", deck = deckIdx })
		else
			fire({ action = "Play", deck = deckIdx })
		end
	end)
end

local LOOP_BTNS = {
	{ name = "Loop05", beats = 0.5 },
	{ name = "Loop1", beats = 1 },
	{ name = "Loop2", beats = 2 },
	{ name = "Loop4", beats = 4 },
	{ name = "Loop8", beats = 8 },
	{ name = "Loop16", beats = 16 },
}

local function setLoopBtnActive(panel, activeBeats)
	for _, lb in ipairs(LOOP_BTNS) do
		local btn = panel:FindFirstChild(lb.name)
		if not btn then
			continue
		end
		BoothTheme.toggle(btn, lb.beats == activeBeats)
	end
end

local function bindLoopButtons(panel, deckIdx)
	for _, lb in ipairs(LOOP_BTNS) do
		local btn = panel:FindFirstChild(lb.name)
		if not btn then
			continue
		end
		btn.MouseButton1Click:Connect(function()
			local s = deckState[deckIdx]
			if s.looping and s.loopBeats == lb.beats then
				fire({ action = "ClearLoop", deck = deckIdx })
				setLoopBtnActive(panel, nil)
			else
				fire({ action = "SetBeatLoop", deck = deckIdx, beats = lb.beats })
				setLoopBtnActive(panel, lb.beats)
			end
		end)
	end
end

local xfTrack = xfPanel:WaitForChild("XFaderTrack")
local xfHandle = xfTrack:WaitForChild("Handle")
local xfDragging = false

local xfReset = xfPanel:WaitForChild("XFader_Reset")
local XF_NEUTRAL = 0.5

local function setXFVisual(pos)
	pos = math.clamp(pos, 0, 1)
	xfHandle.Position = UDim2.new(pos, -8, 0.5, -8)
	tintReset(xfReset, pos, XF_NEUTRAL, 1)
end

xfReset.MouseButton1Click:Connect(function()
	fire({ action = "CancelCrossfade" })
	setXFVisual(XF_NEUTRAL)
	fire({ action = "SetCrossfader", position = XF_NEUTRAL })
end)

xfHandle.MouseButton1Down:Connect(function()
	xfDragging = true
	fire({ action = "CancelCrossfade" })
end)
UIS.InputEnded:Connect(function(input)
	if isPointerPress(input) then
		xfDragging = false
	end
end)
UIS.InputChanged:Connect(function(input)
	if not xfDragging or not isPointerMove(input) then
		return
	end
	local absPos = xfTrack.AbsolutePosition
	local absSize = xfTrack.AbsoluteSize
	local rel = math.clamp((input.Position.X - absPos.X) / absSize.X, 0, 1)
	setXFVisual(rel)
	fire({ action = "SetCrossfader", position = rel })
end)

root.TitleBar.ReleaseBtn.MouseButton1Click:Connect(function()
	fire({ action = "ReleaseBooth" })
	script.Parent.Enabled = false
end)

local seekDragging = { [1] = false, [2] = false }
local volSetters = {}
local volDragging = {}

local function fmtTime(sec)
	sec = math.max(0, math.floor(sec or 0))
	local m = math.floor(sec / 60)
	local s = sec % 60
	return string.format("%d:%02d", m, s)
end

local waveformAvailable = nil
local function probeWaveformAPI()
	if waveformAvailable ~= nil then
		return waveformAvailable
	end
	local ok = pcall(function()
		local img = AssetService:CreateEditableImage({ Size = Vector2.new(2, 2) })
		if not img then
			error("nil image")
		end
		local b = buffer.create(2 * 2 * 4)
		img:WritePixelsBuffer(Vector2.zero, Vector2.new(2, 2), b)
	end)
	waveformAvailable = ok
	if not waveformAvailable then
		warn(
			'[DJ] EditableImage API unavailable. Enable "Allow Mesh & Image APIs" '
				.. "in Experience Settings → Security (requires ID verification). Falling back to a basic bar."
		)
	end
	return waveformAvailable
end

local waveFrameSize = root:WaitForChild("Deck1"):WaitForChild("TrackInfo"):WaitForChild("Waveform").Size
local WAVE_W = waveFrameSize.X.Offset
local WAVE_H = waveFrameSize.Y.Offset
local WINDOW_SECONDS = 24

local waveData = {}

local COL_BG = root.Deck1.TrackInfo.Waveform.BackgroundColor3
local COL_WAVE = Colors.Wave

local function ensureWaveImage(deckIdx, panel)
	local wd = waveData[deckIdx]
	if wd and (wd.img or wd.fallback) then
		return wd
	end
	local info = panel:FindFirstChild("TrackInfo")
	local wave = info and info:FindFirstChild("Waveform")
	local label = wave and wave:FindFirstChild("WaveImage")
	if not label then
		return nil
	end

	wd = waveData[deckIdx] or {}
	wd.imageLabel = label
	wd.waveFrame = wave
	wd.loadingLabel = wave:FindFirstChild("Loading")
	wd.assetId = nil
	wd.scrubRel = nil

	if probeWaveformAPI() then
		local img = AssetService:CreateEditableImage({ Size = Vector2.new(WAVE_W, WAVE_H) })
		if img then
			label.ImageContent = Content.fromObject(img)
			wd.img = img
		else
			wd.fallback = true
		end
	else
		wd.fallback = true
	end

	if wd.fallback then
		local fill = wave:WaitForChild("FallbackFill")
		fill.Visible = true
		wd.fallbackFill = fill
		if wd.loadingLabel then
			wd.loadingLabel.Text = ""
		end
	end

	waveData[deckIdx] = wd
	return wd
end

local function clearImage()
	local buf = buffer.create(WAVE_W * WAVE_H * 4)
	local r = math.floor(COL_BG.R * 255)
	local g = math.floor(COL_BG.G * 255)
	local b = math.floor(COL_BG.B * 255)
	for i = 0, WAVE_W * WAVE_H - 1 do
		local o = i * 4
		buffer.writeu8(buf, o, r)
		buffer.writeu8(buf, o + 1, g)
		buffer.writeu8(buf, o + 2, b)
		buffer.writeu8(buf, o + 3, 255)
	end
	return buf
end

local function setLoadingText(wd, text)
	if wd.loadingLabel and wd.loadingLabel.Text ~= text then
		wd.loadingLabel.Text = text
	end
end

local function requestDeckWaveform(deckIdx, focusTime)
	local wd = waveData[deckIdx]
	if not wd or wd.fallback or not wd.assetId or not script.Parent.Enabled then
		return
	end
	Waveforms.request(wd.assetId, Waveforms.DeckPriority, focusTime)
end

local function preloadLibrary()
	if not probeWaveformAPI() then
		return
	end
	for _, track in browser.library() do
		if track.id then
			Waveforms.request(track.id, Waveforms.LibraryPriority, 0)
		end
	end
end

local function renderWaveform(deckIdx, playRel, entry)
	local wd = waveData[deckIdx]
	if wd.fallback then
		wd.fallbackFill.Size = UDim2.fromScale(math.clamp(playRel, 0, 1), 1)
		return
	end
	if not wd.img or not entry then
		return
	end
	local samples = entry.samples
	local rate = Waveforms.SamplesPerSecond
	local dur = wd.duration
	local lastSample = math.max(1, math.ceil(dur * rate))

	local buf = clearImage()
	local centerTime = playRel * dur
	local midX = WAVE_W / 2
	local accent = ClubAccent.get()

	for x = 0, WAVE_W - 1 do
		local tLeft = centerTime + (x / WAVE_W - 0.5) * WINDOW_SECONDS
		local tRight = centerTime + ((x + 1) / WAVE_W - 0.5) * WINDOW_SECONDS
		if tRight >= 0 and tLeft <= dur then
			local s0 = math.clamp(math.floor(tLeft * rate) + 1, 1, lastSample)
			local s1 = math.clamp(math.floor(tRight * rate) + 1, 1, lastSample)
			local peak = 0
			local hasData = false
			for si = s0, s1 do
				local a = samples[si]
				if a then
					hasData = true
					a = math.abs(a)
					if a > peak then
						peak = a
					end
				end
			end
			if hasData then
				local barH = math.clamp(math.floor(peak * WAVE_H + 0.5), 1, WAVE_H)
				local yTop = math.floor((WAVE_H - barH) / 2)
				local col = if x <= midX then accent else COL_WAVE
				local cr = math.floor(col.R * 255)
				local cg = math.floor(col.G * 255)
				local cb = math.floor(col.B * 255)
				for y = yTop, yTop + barH - 1 do
					local o = (y * WAVE_W + x) * 4
					buffer.writeu8(buf, o, cr)
					buffer.writeu8(buf, o + 1, cg)
					buffer.writeu8(buf, o + 2, cb)
					buffer.writeu8(buf, o + 3, 255)
				end
			end
		end
	end
	wd.img:WritePixelsBuffer(Vector2.zero, Vector2.new(WAVE_W, WAVE_H), buf)
end

local function bindSeekBar(panel, deckIdx)
	local info = panel:FindFirstChild("TrackInfo")
	if not info then
		return
	end
	local wave = info:FindFirstChild("Waveform")
	if not wave then
		return
	end
	local ts = info:FindFirstChild("Timestamp")

	ensureWaveImage(deckIdx, panel)

	local dragStartX = nil
	local dragStartRel = nil

	local function currentRel()
		local s = deckState[deckIdx]
		local dur = s and s.duration or 0
		if dur <= 0 then
			return 0
		end
		return math.clamp((s.timePosition or 0) / dur, 0, 1)
	end

	wave.InputBegan:Connect(function(input)
		if isPointerPress(input) then
			seekDragging[deckIdx] = true
			dragStartX = input.Position.X
			dragStartRel = (waveData[deckIdx] and waveData[deckIdx].scrubRel) or currentRel()
		end
	end)

	UIS.InputChanged:Connect(function(input)
		if not seekDragging[deckIdx] or not isPointerMove(input) then
			return
		end
		if not dragStartX then
			return
		end
		local wd = waveData[deckIdx]
		local dur = wd and wd.duration or (deckState[deckIdx] and deckState[deckIdx].duration) or 0
		if dur <= 0 then
			return
		end
		local dx = input.Position.X - dragStartX
		local secondsPerPixel = WINDOW_SECONDS / wave.AbsoluteSize.X
		local deltaSeconds = -dx * secondsPerPixel
		local newRel = math.clamp(dragStartRel + deltaSeconds / dur, 0, 1)
		wd.scrubRel = newRel
		if ts then
			ts.Text = fmtTime(newRel * dur) .. " / " .. fmtTime(dur)
		end
	end)

	UIS.InputEnded:Connect(function(input)
		if isPointerPress(input) and seekDragging[deckIdx] then
			seekDragging[deckIdx] = false
			dragStartX = nil
			local wd = waveData[deckIdx]
			local dur = wd and wd.duration or 0
			if wd and wd.scrubRel and dur > 0 then
				local target = wd.scrubRel
				fire({ action = "SeekTo", deck = deckIdx, time = target * dur })
				requestDeckWaveform(deckIdx, target * dur)
				wd.pendingSeek = target
				wd.pendingSince = os.clock()
				wd.scrubRel = nil
			elseif wd then
				wd.scrubRel = nil
			end
		end
	end)
end

local function bindVolumeSlider(panel, deckIdx)
	local track = panel:FindFirstChild("Vol_Track")
	if not track then
		return
	end
	local valLbl = panel:FindFirstChild("Vol_Val")
	local setV, isDragging = bindSlider(track, 0, DeckConfig.MaxVolume, function(val)
		fire({ action = "SetDeckVolume", deck = deckIdx, volume = val })
		if valLbl then
			valLbl.Text = tostring(math.floor(val * 100 + 0.5))
		end
	end, DeckConfig.DefaultVolume, panel:WaitForChild("Vol_Reset"))
	setV(DeckConfig.DefaultVolume)
	if valLbl then
		valLbl.Text = tostring(math.floor(DeckConfig.DefaultVolume * 100 + 0.5))
	end
	volSetters[deckIdx] = setV
	volDragging[deckIdx] = isDragging
end

local TEMPO_SNAP = 0.003
local FILTER_SNAP = 0.05

local tempoSetters, tempoDragging = {}, {}
local deckTempo = { [1] = 1, [2] = 1 }
local nudgeHeld = { [1] = 0, [2] = 0 }
local filterSetters, filterDragging = {}, {}

local function formatTempo(offset: number): string
	if math.abs(offset) < 0.0005 then
		return "0.0%"
	end
	return string.format("%+.1f%%", offset * 100)
end

local function formatFilter(value: number): string
	if math.abs(value) < FILTER_SNAP then
		return "OFF"
	end
	return (if value < 0 then "LP " else "HP ") .. tostring(math.floor(math.abs(value) * 100 + 0.5))
end

local function bindTempoSlider(panel, deckIdx)
	local valLbl = panel:WaitForChild("Tempo_Val")
	local setV, isDragging = bindSlider(
		panel:WaitForChild("Tempo_Track"),
		-DeckConfig.TempoRange,
		DeckConfig.TempoRange,
		function(val)
			if math.abs(val) < TEMPO_SNAP then
				val = 0
			end
			valLbl.Text = formatTempo(val)
			fire({ action = "SetTempo", deck = deckIdx, tempo = 1 + val })
		end,
		0,
		panel:WaitForChild("Tempo_Reset")
	)
	setV(0)
	tempoSetters[deckIdx] = setV
	tempoDragging[deckIdx] = isDragging
end

local function bindFilterSlider(panel, deckIdx)
	local valLbl = panel:WaitForChild("Filter_Val")
	local setV, isDragging = bindSlider(panel:WaitForChild("Filter_Track"), -1, 1, function(val)
		if math.abs(val) < FILTER_SNAP then
			val = 0
		end
		valLbl.Text = formatFilter(val)
		fire({ action = "SetFilter", deck = deckIdx, value = val })
	end, 0, panel:WaitForChild("Filter_Reset"))
	setV(0)
	filterSetters[deckIdx] = setV
	filterDragging[deckIdx] = isDragging
end

local function showTempo(panel, deckIdx)
	local held = nudgeHeld[deckIdx]
	local label = panel.Tempo_Val
	if held ~= 0 then
		label.Text = formatTempo(deckTempo[deckIdx] * (1 + held * DeckConfig.NudgeAmount) - 1)
		label.TextColor3 = Colors.White
	else
		label.Text = formatTempo(deckTempo[deckIdx] - 1)
		label.TextColor3 = Colors.Muted
	end
end

local function bindSyncAndNudge(panel, deckIdx)
	panel:WaitForChild("SyncBtn").MouseButton1Click:Connect(function()
		fire({ action = "ToggleSync", deck = deckIdx })
	end)
	for _, entry in { { name = "NudgeDown", direction = -1 }, { name = "NudgeUp", direction = 1 } } do
		local button = panel:WaitForChild(entry.name)
		local held = false
		local function release()
			if held then
				held = false
				nudgeHeld[deckIdx] = 0
				BoothTheme.toggle(button, false)
				showTempo(panel, deckIdx)
				fire({ action = "Nudge", deck = deckIdx, direction = 0 })
			end
		end
		button.InputBegan:Connect(function(input)
			if isPointerPress(input) and not held then
				held = true
				nudgeHeld[deckIdx] = entry.direction
				BoothTheme.toggle(button, true)
				showTempo(panel, deckIdx)
				fire({ action = "Nudge", deck = deckIdx, direction = entry.direction })
			end
		end)
		button.InputEnded:Connect(function(input)
			if isPointerPress(input) then
				release()
			end
		end)
		button.MouseLeave:Connect(release)
	end
end

local function updateTempoAndFilter(panel, deckIdx, s)
	if s.tempo and tempoSetters[deckIdx] and not tempoDragging[deckIdx]() then
		deckTempo[deckIdx] = s.tempo
		tempoSetters[deckIdx](s.tempo - 1)
		showTempo(panel, deckIdx)
	end
	if s.filter and filterSetters[deckIdx] and not filterDragging[deckIdx]() then
		filterSetters[deckIdx](s.filter)
		panel.Filter_Val.Text = formatFilter(s.filter)
	end
	local sync = panel:FindFirstChild("SyncBtn")
	if sync then
		BoothTheme.toggle(sync, s.synced and s.hasGrid)
		if s.synced and not s.hasGrid then
			sync.BackgroundColor3 = Colors.WarningDim
			sync.TextColor3 = Colors.Warning
		elseif not s.synced then
			sync.BackgroundColor3 = Colors.Button
			sync.TextColor3 = Colors.ButtonText
		end
	end
end

local function updateFXBtn(panel, btnName, isOn)
	local btn = panel:FindFirstChild(btnName)
	if btn then
		BoothTheme.toggle(btn, isOn)
	end
end

local function updateDeckDisplay(panel, deckIdx, s)
	if not s then
		return
	end
	deckState[deckIdx] = s
	local info = panel:FindFirstChild("TrackInfo")
	if info then
		info.TrackName.Text = s.trackName or "No track"
		local metaParts = {}
		if s.bpm then
			table.insert(metaParts, formatBpm(s.bpm))
		end
		if s.trackKey then
			table.insert(metaParts, "Key " .. s.trackKey)
		end
		info.TrackMeta.Text = #metaParts > 0 and table.concat(metaParts, "  ·  ") or "---"
		local wd = waveData[deckIdx]
		if wd then
			wd.duration = s.duration
			local audioPlayer = djAudioFolder and djAudioFolder:FindFirstChild("Deck" .. deckIdx .. "_Player")
			if audioPlayer then
				local curAsset = audioPlayer.AssetId
				if curAsset ~= "" and curAsset ~= wd.assetId then
					wd.assetId = curAsset
					wd.renderedVersion = nil
					wd.lastRenderRel = nil
					requestDeckWaveform(deckIdx, s.timePosition or 0)
				end
			end
		end
		local ts = info:FindFirstChild("Timestamp")
		if ts and not seekDragging[deckIdx] then
			ts.Text = fmtTime(s.timePosition) .. " / " .. fmtTime(s.duration)
		end
		local badge = info:FindFirstChild("Badge")
		if badge then
			badge.Text = if s.isPlaying then "LIVE" else "CUED"
			BoothTheme.toggle(badge, s.isPlaying)
		end
	end
	local pb = panel:FindFirstChild("PlayBtn")
	if pb then
		pb.Text = if s.isPlaying then "PAUSE" else "PLAY"
		BoothTheme.toggle(pb, s.isPlaying)
	end
	updateTempoAndFilter(panel, deckIdx, s)
	local eqSetters = sliderSetters[deckIdx]
	if eqSetters then
		for key, value in { hi = s.eqHi, mid = s.eqMid, lo = s.eqLo } do
			local entry = eqSetters[key]
			if entry and type(value) == "number" and not entry.dragging() then
				eqLocal[deckIdx][key] = value
				entry.set(value)
			end
		end
	end
	updateFXBtn(panel, "FXReverb", s.fxReverb)
	updateFXBtn(panel, "FXEcho", s.fxEcho)
	updateFXBtn(panel, "FXDist", s.fxDistortion)
	local loopPanel = (deckIdx == 1) and d1Panel or d2Panel
	setLoopBtnActive(loopPanel, s.looping and s.loopBeats or nil)
	if volSetters[deckIdx] and s.volume then
		local dragging = volDragging[deckIdx] and volDragging[deckIdx]()
		if not dragging then
			volSetters[deckIdx](s.volume)
			local valLbl = panel:FindFirstChild("Vol_Val")
			if valLbl then
				valLbl.Text = tostring(math.floor(s.volume * 100 + 0.5))
			end
		end
	end
end

DJ_StateSync.OnClientEvent:Connect(function(st)
	updateDeckDisplay(d1Panel, 1, st.deck1)
	updateDeckDisplay(d2Panel, 2, st.deck2)
	if not xfDragging and st.xfPos then
		setXFVisual(st.xfPos)
	end
end)

DJ_Action.OnClientEvent:Connect(function(args)
	if type(args) ~= "table" then
		return
	end
	if args.action == "TakeoverGranted" then
		script.Parent:SetAttribute("Simple", args.simple)
		script.Parent.Enabled = true
		if args.simple then
			return
		end
		for deckIdx = 1, 2 do
			local s = deckState[deckIdx]
			requestDeckWaveform(deckIdx, s.timePosition or 0)
		end
		preloadLibrary()
	elseif args.action == "BoothReleased" then
		script.Parent.Enabled = false
	end
end)

bindEQSliders(d1Panel, 1)
bindEQSliders(d2Panel, 2)
bindFXButtons(d1Panel, 1)
bindFXButtons(d2Panel, 2)
bindPlayBtn(d1Panel, 1)
bindPlayBtn(d2Panel, 2)
bindLoopButtons(d1Panel, 1)
bindLoopButtons(d2Panel, 2)
bindSeekBar(d1Panel, 1)
bindSeekBar(d2Panel, 2)
bindVolumeSlider(d1Panel, 1)
bindVolumeSlider(d2Panel, 2)
bindTempoSlider(d1Panel, 1)
bindTempoSlider(d2Panel, 2)
bindFilterSlider(d1Panel, 1)
bindFilterSlider(d2Panel, 2)
bindSyncAndNudge(d1Panel, 1)
bindSyncAndNudge(d2Panel, 2)

local function livePlayRel(deckIdx, duration)
	local ap = djAudioFolder and djAudioFolder:FindFirstChild("Deck" .. deckIdx .. "_Player")
	local pos = ap and ap.TimePosition or 0
	return math.clamp(pos / duration, 0, 1)
end

local renderToggle = 1
RunService.RenderStepped:Connect(function()
	if not script.Parent.Enabled or not root.Visible then
		return
	end
	renderToggle = (renderToggle == 1) and 2 or 1
	local deckIdx = renderToggle
	local wd = waveData[deckIdx]
	if not wd or not wd.assetId then
		return
	end
	local entry = if wd.fallback then nil else Waveforms.get(wd.assetId)
	if not wd.fallback then
		if entry == nil or entry.loadedCount == 0 then
			setLoadingText(wd, if entry and entry.failed then "no waveform" else "loading waveform…")
		else
			setLoadingText(wd, "")
		end
	end
	if not wd.duration and entry and entry.duration > 0 then
		wd.duration = entry.duration
	end
	if not wd.duration or wd.duration <= 0 or not (entry or wd.fallback) then
		return
	end
	local playRel
	if wd.scrubRel ~= nil then
		playRel = wd.scrubRel
	elseif wd.pendingSeek ~= nil then
		local liveRel = livePlayRel(deckIdx, wd.duration)
		if math.abs(liveRel - wd.pendingSeek) < 0.01 or (os.clock() - wd.pendingSince) > 0.6 then
			wd.pendingSeek = nil
			playRel = liveRel
		else
			playRel = wd.pendingSeek
		end
	else
		playRel = livePlayRel(deckIdx, wd.duration)
	end
	local version = entry and entry.version
	local lastRel = wd.lastRenderRel
	local pixelStep = (WINDOW_SECONDS / wd.duration) / WAVE_W
	local accent = ClubAccent.get()
	if
		lastRel == nil
		or version ~= wd.renderedVersion
		or accent ~= wd.renderedAccent
		or math.abs(playRel - lastRel) >= pixelStep * 0.5
	then
		wd.lastRenderRel = playRel
		wd.renderedAccent = accent
		wd.renderedVersion = version
		renderWaveform(deckIdx, playRel, entry)
	end
end)

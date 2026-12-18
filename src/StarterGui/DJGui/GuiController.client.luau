local AssetService = game:GetService("AssetService")
local HttpService = game:GetService("HttpService")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")

local DeckConfig = require(RS:WaitForChild("Config"):WaitForChild("DJ")).Deck
local remotes = RS:WaitForChild("Remotes")
local DJ_Action = remotes:WaitForChild("DJ_Action")
local DJ_StateSync = remotes:WaitForChild("DJ_StateSync")
local DJ_Crates = remotes:WaitForChild("DJ_Crates")

local root = script.Parent:WaitForChild("Root")
local d1Panel = root:WaitForChild("Deck1")
local d2Panel = root:WaitForChild("Deck2")
local xfPanel = root:WaitForChild("CrossfaderPanel")
local browser = root:WaitForChild("TrackBrowser")

local djAudioFolder = workspace:WaitForChild("DJAudio", 30)

local function fire(args)
	DJ_Action:FireServer(args)
end
local function fireCrate(args)
	DJ_Crates:FireServer(args)
end

local trackLibrary = {}
local deckState = { [1] = {}, [2] = {} }
local sliderSetters = {}

local playedTracks = {}
local NAME_UNPLAYED = Color3.fromRGB(220, 220, 230)
local NAME_PLAYED = Color3.fromRGB(80, 150, 255)

local crates = {}
local selectedCrate = "All"
local selectedCrateLabel = "All Tracks"
local browserView = "grid"
local openCratePicker
local cratePicker
local rebuildPickerOptions

local reorderArmedIdx = nil
local manualSort = true
local refreshBrowser
local crateTitle = browser:WaitForChild("CrateTitle")

local function selectedCrateIsCustom()
	if selectedCrate == "All" then
		return false
	end
	for _, c in ipairs(crates) do
		if c.name == selectedCrate then
			return c.custom == true
		end
	end
	return false
end

local function isPointerPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function isPointerMove(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

local COL = {
	bg = Color3.fromRGB(40, 40, 50),
	bgActive = Color3.fromRGB(30, 60, 90),
	bgKilled = Color3.fromRGB(80, 25, 25),
	bgFX = Color3.fromRGB(30, 65, 45),
	bgLoop = Color3.fromRGB(25, 60, 30),
	textDim = Color3.fromRGB(200, 200, 210),
	textInfo = Color3.fromRGB(100, 180, 255),
	textKill = Color3.fromRGB(255, 100, 100),
	textFX = Color3.fromRGB(100, 255, 160),
	textLoop = Color3.fromRGB(100, 255, 140),
}

local function bindSlider(track, minVal, maxVal, onChange)
	local fill = track:WaitForChild("Fill")
	local handle = track:WaitForChild("Handle")
	local dragging = false
	local halfHandle = handle.AbsoluteSize.X > 0 and (handle.AbsoluteSize.X / 2) or 5

	local function setVisual(val)
		local t = (val - minVal) / (maxVal - minVal)
		t = math.clamp(t, 0, 1)
		fill.Size = UDim2.fromScale(t, 1)
		handle.Position = UDim2.new(t, -halfHandle, 0.5, -handle.AbsoluteSize.Y / 2)
	end

	handle.MouseButton1Down:Connect(function()
		dragging = true
	end)
	UIS.InputEnded:Connect(function(input)
		if isPointerPress(input) then
			dragging = false
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if not dragging or not isPointerMove(input) then
			return
		end
		local absPos = track.AbsolutePosition
		local absSize = track.AbsoluteSize
		local rel = math.clamp((input.Position.X - absPos.X) / absSize.X, 0, 1)
		local val = minVal + (maxVal - minVal) * rel
		setVisual(val)
		onChange(val)
	end)

	return setVisual, function()
		return dragging
	end
end

local eqLocal = {
	[1] = { hi = 0, mid = 0, lo = 0 },
	[2] = { hi = 0, mid = 0, lo = 0 },
}

local function sendEQ(deckIdx)
	local e = eqLocal[deckIdx]
	fire({ action = "SetEQ", deck = deckIdx, low = e.lo, mid = e.mid, high = e.hi })
end

local function bindEQSliders(panel, deckIdx)
	sliderSetters[deckIdx] = {}
	local bands = {
		{ name = "EQHi_Track", key = "hi" },
		{ name = "EQMid_Track", key = "mid" },
		{ name = "EQLo_Track", key = "lo" },
	}
	for _, b in ipairs(bands) do
		local track = panel:WaitForChild(b.name)
		local key = b.key
		local setV = bindSlider(track, -DeckConfig.EqRangeDb, DeckConfig.EqRangeDb, function(val)
			eqLocal[deckIdx][key] = val
			sendEQ(deckIdx)
		end)
		setV(0)
		sliderSetters[deckIdx][key] = setV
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
			local isOn = not deckState[deckIdx][f.key]
			if isOn then
				btn.BackgroundColor3 = COL.bgFX
				btn.TextColor3 = COL.textFX
			else
				btn.BackgroundColor3 = COL.bg
				btn.TextColor3 = COL.textDim
			end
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
		if lb.beats == activeBeats then
			btn.BackgroundColor3 = Color3.fromRGB(25, 60, 30)
			btn.TextColor3 = Color3.fromRGB(100, 255, 140)
		else
			btn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
			btn.TextColor3 = Color3.fromRGB(200, 200, 210)
		end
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
local xfFill = xfTrack:WaitForChild("Fill")
local xfDragging = false

local function setXFVisual(pos)
	pos = math.clamp(pos, 0, 1)
	xfFill.Size = UDim2.fromScale(pos, 1)
	xfHandle.Position = UDim2.new(pos, -8, 0.5, -8)
end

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

local browserTemplate = browser:WaitForChild("EntryTemplate")
local browserScroll = browser:WaitForChild("TrackScroll")

local browserSort = "name"

local function keyLess(a, b)
	a = a or ""
	b = b or ""
	local an, al = string.match(a, "^(%d+)(%a*)")
	local bn, bl = string.match(b, "^(%d+)(%a*)")
	if an and bn then
		local ai, bi = tonumber(an), tonumber(bn)
		if ai ~= bi then
			return ai < bi
		end
		return (al or "") < (bl or "")
	end
	return a < b
end

local function currentCrateIndices()
	if selectedCrate == "All" then
		local all = {}
		for i = 1, #trackLibrary do
			all[i] = i
		end
		return all
	end
	for _, c in ipairs(crates) do
		if c.name == selectedCrate then
			local out = {}
			for _, idx in ipairs(c.indices) do
				out[#out + 1] = idx
			end
			return out
		end
	end
	local all = {}
	for i = 1, #trackLibrary do
		all[i] = i
	end
	return all
end

refreshBrowser = function()
	for _, entry in ipairs(browserScroll:GetChildren()) do
		if entry:IsA("Frame") then
			entry:Destroy()
		end
	end
	local isCustom = selectedCrateIsCustom()
	local order = currentCrateIndices()
	local useSavedOrder = isCustom and manualSort
	if not useSavedOrder then
		table.sort(order, function(ia, ib)
			local a, b = trackLibrary[ia], trackLibrary[ib]
			if not a or not b then
				return false
			end
			if browserSort == "bpm" then
				local av, bv = a.bpm or 0, b.bpm or 0
				if av ~= bv then
					return av < bv
				end
				return (a.name or "") < (b.name or "")
			elseif browserSort == "key" then
				if (a.key or "") ~= (b.key or "") then
					return keyLess(a.key, b.key)
				end
				return (a.name or "") < (b.name or "")
			else
				return (a.name or a.id or "") < (b.name or b.id or "")
			end
		end)
	end
	for displayPos, idx in ipairs(order) do
		local t = trackLibrary[idx]
		local row = browserTemplate:Clone()
		row.Name = "Track_" .. idx
		row.LayoutOrder = displayPos
		row.Visible = true
		local nameLbl = row:FindFirstChild("TrackName")
		local metaLbl = row:FindFirstChild("TrackMeta")
		local loadD1 = row:FindFirstChild("LoadD1")
		local loadD2 = row:FindFirstChild("LoadD2")
		local addBtn = row:FindFirstChild("AddBtn")
		local grab = row:FindFirstChild("GrabHandle")
		if nameLbl then
			nameLbl.Text = t.name or ("Track " .. tostring(string.match(t.id or "", "%d+") or "?"))
			nameLbl.TextColor3 = playedTracks[idx] and NAME_PLAYED or NAME_UNPLAYED
		end
		if metaLbl then
			local parts = {}
			if t.bpm then
				table.insert(parts, t.bpm .. " BPM")
			end
			if t.key then
				table.insert(parts, t.key)
			end
			metaLbl.Text = #parts > 0 and table.concat(parts, "  ·  ") or "--"
		end
		if loadD1 then
			loadD1.MouseButton1Click:Connect(function()
				fire({ action = "LoadTrack", deck = 1, trackIndex = idx })
				playedTracks[idx] = true
				if nameLbl then
					nameLbl.TextColor3 = NAME_PLAYED
				end
			end)
		end
		if loadD2 then
			loadD2.MouseButton1Click:Connect(function()
				fire({ action = "LoadTrack", deck = 2, trackIndex = idx })
				playedTracks[idx] = true
				if nameLbl then
					nameLbl.TextColor3 = NAME_PLAYED
				end
			end)
		end
		if addBtn then
			addBtn.MouseButton1Click:Connect(function()
				openCratePicker(idx)
			end)
		end
		if grab then
			local canReorder = isCustom and manualSort
			grab.Visible = canReorder
			if reorderArmedIdx == idx then
				row.BackgroundColor3 = Color3.fromRGB(40, 60, 90)
				grab.BackgroundColor3 = Color3.fromRGB(90, 130, 200)
				grab.Text = "●"
			end
			if canReorder then
				grab.MouseButton1Click:Connect(function()
					if reorderArmedIdx == nil then
						reorderArmedIdx = idx
						crateTitle.Text = "Moving — tap a row"
						refreshBrowser()
					elseif reorderArmedIdx == idx then
						reorderArmedIdx = nil
						crateTitle.Text = selectedCrateLabel
						refreshBrowser()
					else
						fireCrate({
							action = "ReorderCrate",
							crate = selectedCrate,
							trackIndex = reorderArmedIdx,
							targetPos = displayPos,
						})
						reorderArmedIdx = nil
						crateTitle.Text = selectedCrateLabel
					end
				end)
			end
		end
		row.Parent = browserScroll
	end
end

local sortBtns = {
	{ btn = browser:WaitForChild("SortName"), mode = "name" },
	{ btn = browser:WaitForChild("SortBPM"), mode = "bpm" },
	{ btn = browser:WaitForChild("SortKey"), mode = "key" },
}

local function setActiveSort(mode)
	browserSort = mode
	manualSort = false
	for _, sb in ipairs(sortBtns) do
		if sb.mode == mode then
			sb.btn.BackgroundColor3 = Color3.fromRGB(30, 60, 90)
			sb.btn.TextColor3 = Color3.fromRGB(100, 180, 255)
		else
			sb.btn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
			sb.btn.TextColor3 = Color3.fromRGB(180, 180, 195)
		end
	end
	refreshBrowser()
end

for _, sb in ipairs(sortBtns) do
	sb.btn.MouseButton1Click:Connect(function()
		setActiveSort(sb.mode)
	end)
end
setActiveSort("name")

local resetBtn = browser:FindFirstChild("ResetPlayed")
if resetBtn then
	resetBtn.MouseButton1Click:Connect(function()
		playedTracks = {}
		refreshBrowser()
	end)
end

local crateGrid = browser:WaitForChild("CrateGrid")
local crateCardTmpl = browser:WaitForChild("CrateCardTemplate")
local backBtn = browser:WaitForChild("BackBtn")
local DEFAULT_CRATE_ICON = ""

local trackViewEls = {
	browser:FindFirstChild("SortName"),
	browser:FindFirstChild("SortBPM"),
	browser:FindFirstChild("SortKey"),
	browser:FindFirstChild("ResetPlayed"),
	browserScroll,
	backBtn,
	crateTitle,
}

local function setBrowserView(view)
	browserView = view
	local inTracks = (view == "tracks")
	crateGrid.Visible = not inTracks
	for _, el in ipairs(trackViewEls) do
		if el then
			el.Visible = inTracks
		end
	end
end

local function rebuildCrateGrid()
	for _, c in ipairs(crateGrid:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local entries =
		{ { key = "All", label = "All Tracks", count = #trackLibrary, icon = DEFAULT_CRATE_ICON, custom = false } }
	for _, c in ipairs(crates) do
		entries[#entries + 1] = {
			key = c.name,
			label = c.name,
			count = #c.indices,
			icon = c.icon or DEFAULT_CRATE_ICON,
			custom = c.custom == true,
		}
	end
	for order, e in ipairs(entries) do
		local card = crateCardTmpl:Clone()
		card.Name = "Crate_" .. e.key
		card.LayoutOrder = order
		card.Visible = true
		local icon = card:FindFirstChild("Icon")
		local nm = card:FindFirstChild("CrateName")
		local ct = card:FindFirstChild("TrackCount")
		local hit = card:FindFirstChild("Hit")
		local accent = card:FindFirstChild("CustomAccent")
		local del = card:FindFirstChild("DeleteBtn")
		if icon then
			icon.Image = (e.icon and e.icon ~= "") and e.icon or ""
			icon.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		end
		if nm then
			nm.Text = e.label
			nm.Size = e.custom and UDim2.new(1, -78, 0, 18) or UDim2.new(1, -52, 0, 18)
		end
		if ct then
			ct.Text = e.count == 1 and "1 track" or (e.count .. " tracks")
		end
		if accent then
			accent.Visible = e.custom
		end
		if del then
			del.Visible = e.custom
			if e.custom then
				local armed = false
				local resetToken = 0
				del.MouseButton1Click:Connect(function()
					if not armed then
						armed = true
						del.Text = "?"
						del.BackgroundColor3 = Color3.fromRGB(120, 40, 45)
						resetToken += 1
						local myToken = resetToken
						task.delay(2.5, function()
							if myToken == resetToken and armed then
								armed = false
								del.Text = "\u{1F5D1}"
								del.BackgroundColor3 = Color3.fromRGB(70, 35, 40)
							end
						end)
					else
						fireCrate({ action = "DeleteCrate", name = e.key })
					end
				end)
			end
		end
		if hit then
			hit.MouseButton1Click:Connect(function()
				selectedCrate = e.key
				selectedCrateLabel = e.label
				crateTitle.Text = e.label
				reorderArmedIdx = nil
				manualSort = true
				for _, sb in ipairs(sortBtns) do
					sb.btn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
					sb.btn.TextColor3 = Color3.fromRGB(180, 180, 195)
				end
				setBrowserView("tracks")
				refreshBrowser()
			end)
		end
		card.Parent = crateGrid
	end
end

backBtn.MouseButton1Click:Connect(function()
	reorderArmedIdx = nil
	setBrowserView("grid")
end)

setBrowserView("grid")
rebuildCrateGrid()

cratePicker = browser:WaitForChild("CratePicker")
local pickerList = cratePicker:WaitForChild("List")
local pickerOptTmpl = pickerList:WaitForChild("OptionTemplate")
local pickerHeader = cratePicker:WaitForChild("Header")
local pickerClose = cratePicker:WaitForChild("CloseBtn")
local pickerNameBox = cratePicker.NewRow:WaitForChild("NameBox")
local pickerCreate = cratePicker.NewRow:WaitForChild("CreateBtn")
local pickerTrackIdx = nil

rebuildPickerOptions = function()
	for _, c in ipairs(pickerList:GetChildren()) do
		if c:IsA("TextButton") and c.Name ~= "OptionTemplate" then
			c:Destroy()
		end
	end
	local anyCustom = false
	local order = 0
	for _, c in ipairs(crates) do
		if c.custom then
			anyCustom = true
			order += 1
			local opt = pickerOptTmpl:Clone()
			opt.Name = "Opt_" .. c.name
			opt.Visible = true
			opt.LayoutOrder = order
			local inCrate = false
			if pickerTrackIdx then
				for _, libIdx in ipairs(c.indices) do
					if libIdx == pickerTrackIdx then
						inCrate = true
						break
					end
				end
			end
			opt.Text = (inCrate and "✓ " or "") .. c.name
			opt.TextColor3 = inCrate and Color3.fromRGB(120, 255, 160) or Color3.fromRGB(220, 220, 230)
			opt.MouseButton1Click:Connect(function()
				if pickerTrackIdx then
					if inCrate then
						fireCrate({ action = "RemoveFromCrate", crate = c.name, trackIndex = pickerTrackIdx })
					else
						fireCrate({ action = "AddToCrate", crate = c.name, trackIndex = pickerTrackIdx })
					end
				end
				cratePicker.Visible = false
			end)
			opt.Parent = pickerList
		end
	end
	if not anyCustom then
		local hint = pickerOptTmpl:Clone()
		hint.Name = "NoCratesHint"
		hint.Visible = true
		hint.LayoutOrder = 0
		hint.Text = "No crates yet — make one below"
		hint.TextColor3 = Color3.fromRGB(130, 130, 150)
		hint.BackgroundTransparency = 1
		hint.Active = false
		hint.AutoButtonColor = false
		hint.Parent = pickerList
	end
end

openCratePicker = function(trackIdx)
	pickerTrackIdx = trackIdx
	local t = trackLibrary[trackIdx]
	pickerHeader.Text = "Add to crate: " .. ((t and t.name) or "track")
	pickerNameBox.Text = ""
	rebuildPickerOptions()
	cratePicker.Visible = true
end

pickerClose.MouseButton1Click:Connect(function()
	cratePicker.Visible = false
end)

local function submitNewCrate()
	local name = pickerNameBox.Text
	if name and #name:gsub("%s", "") > 0 then
		fireCrate({ action = "CreateCrate", name = name })
		pickerNameBox.Text = ""
	end
end
pickerCreate.MouseButton1Click:Connect(submitNewCrate)
pickerNameBox.FocusLost:Connect(function(enterPressed)
	if enterPressed then
		submitNewCrate()
	end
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

local WAVE_W = 244
local WAVE_H = 44
local WINDOW_SECONDS = 24

local waveData = {}

local waveformCache = {}

local COL_BG = Color3.fromRGB(14, 14, 18)
local COL_WAVE = Color3.fromRGB(70, 140, 255)
local COL_PLAYED = Color3.fromRGB(90, 90, 110)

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
	wd.samples = nil
	wd.assetId = nil
	wd.genToken = 0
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

local function generateWaveform(deckIdx, audioPlayer)
	local wd = waveData[deckIdx]
	if not wd then
		return
	end
	wd.genToken += 1
	local token = wd.genToken
	wd.samples = nil
	wd.lastRenderRel = nil

	local assetId = audioPlayer.AssetId

	local cached = waveformCache[assetId]
	if cached then
		wd.samples = cached.samples
		wd.duration = cached.duration
		wd.lastRenderRel = nil
		if wd.loadingLabel then
			wd.loadingLabel.Text = ""
		end
		return
	end

	if wd.loadingLabel then
		wd.loadingLabel.Text = "loading waveform…"
	end
	task.spawn(function()
		local t0 = os.clock()
		while (not audioPlayer.IsReady or audioPlayer.TimeLength <= 0) and os.clock() - t0 < 10 do
			task.wait(0.15)
			if wd.genToken ~= token then
				return
			end
		end
		if wd.genToken ~= token then
			return
		end
		if not audioPlayer.IsReady or audioPlayer.TimeLength <= 0 then
			if wd.loadingLabel then
				wd.loadingLabel.Text = "no waveform"
			end
			return
		end
		local dur = audioPlayer.TimeLength
		wd.duration = dur
		if wd.fallback then
			if wd.loadingLabel then
				wd.loadingLabel.Text = ""
			end
			return
		end
		local sampleCount = math.clamp(math.floor(dur / 0.03), 200, 4000)
		local ok, result = pcall(function()
			return audioPlayer:GetWaveformAsync(NumberRange.new(0, dur), sampleCount)
		end)
		if wd.genToken ~= token then
			return
		end
		if ok and result and #result > 0 then
			wd.samples = result
			wd.lastRenderRel = nil
			waveformCache[assetId] = { samples = result, duration = dur }
			if wd.loadingLabel then
				wd.loadingLabel.Text = ""
			end
		else
			if wd.loadingLabel then
				wd.loadingLabel.Text = "no waveform"
			end
		end
	end)
end

local function renderWaveform(deckIdx, playRel)
	local wd = waveData[deckIdx]
	if not wd then
		return
	end
	if wd.fallback then
		if wd.fallbackFill then
			wd.fallbackFill.Size = UDim2.fromScale(math.clamp(playRel, 0, 1), 1)
		end
		return
	end
	if not wd.img or not wd.samples then
		return
	end
	local samples = wd.samples
	local nSamples = #samples
	local dur = wd.duration or 1

	local buf = clearImage()
	local centerTime = playRel * dur
	local midX = WAVE_W / 2
	local samplesPerSec = nSamples / dur

	for x = 0, WAVE_W - 1 do
		local tLeft = centerTime + (x / WAVE_W - 0.5) * WINDOW_SECONDS
		local tRight = centerTime + ((x + 1) / WAVE_W - 0.5) * WINDOW_SECONDS
		if tRight >= 0 and tLeft <= dur then
			local s0 = math.clamp(math.floor(tLeft * samplesPerSec) + 1, 1, nSamples)
			local s1 = math.clamp(math.floor(tRight * samplesPerSec) + 1, 1, nSamples)
			if s1 < s0 then
				s0, s1 = s1, s0
			end
			local peak = 0
			for si = s0, s1 do
				local a = samples[si]
				if a < 0 then
					a = -a
				end
				if a > peak then
					peak = a
				end
			end
			local barH = math.clamp(math.floor(peak * WAVE_H + 0.5), 1, WAVE_H)
			local yTop = math.floor((WAVE_H - barH) / 2)
			local col = (x <= midX) and COL_PLAYED or COL_WAVE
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
	wd.img:WritePixelsBuffer(Vector2.zero, Vector2.new(WAVE_W, WAVE_H), buf)
end

local overlay = root:WaitForChild("LoadingOverlay")
local overlayBar = overlay:WaitForChild("BarBg"):WaitForChild("BarFill")
local overlayStat = overlay:WaitForChild("Status")

local PRELOAD_BATCH = 6

local function preloadOne(assetId, parentFolder)
	if waveformCache[assetId] then
		return
	end
	local tp = Instance.new("AudioPlayer")
	tp.Parent = parentFolder
	tp.AssetId = assetId
	local t0 = os.clock()
	while (not tp.IsReady or tp.TimeLength <= 0) and os.clock() - t0 < 12 do
		task.wait(0.1)
	end
	if tp.IsReady and tp.TimeLength > 0 then
		local dur = tp.TimeLength
		local sampleCount = math.clamp(math.floor(dur / 0.03), 200, 4000)
		local ok, res = pcall(function()
			return tp:GetWaveformAsync(NumberRange.new(0, dur), sampleCount)
		end)
		if ok and res and #res > 0 then
			waveformCache[assetId] = { samples = res, duration = dur }
		end
	end
	tp:Destroy()
end

local preloadStarted = false
local function preloadAllWaveforms()
	if preloadStarted then
		return
	end
	preloadStarted = true

	local assets = {}
	local seen = {}
	for _, t in ipairs(trackLibrary) do
		if t.id and not seen[t.id] then
			seen[t.id] = true
			table.insert(assets, t.id)
		end
	end

	local total = #assets
	if total == 0 then
		overlay.Visible = false
		return
	end

	overlay.Visible = true
	overlayBar.Size = UDim2.fromScale(0, 1)
	overlayStat.Text = "Loading waveforms… 0/" .. total

	task.spawn(function()
		local folder = Instance.new("Folder")
		folder.Name = "WaveformPreload"
		folder.Parent = workspace

		local completed = 0
		local idx = 1
		while idx <= total do
			local batchEnd = math.min(idx + PRELOAD_BATCH - 1, total)
			local batchDone = 0
			local batchSize = batchEnd - idx + 1
			for b = idx, batchEnd do
				local assetId = assets[b]
				task.spawn(function()
					preloadOne(assetId, folder)
					completed += 1
					batchDone += 1
					overlayBar.Size = UDim2.fromScale(completed / total, 1)
					overlayStat.Text = "Loading waveforms… " .. completed .. "/" .. total
				end)
			end
			local bt0 = os.clock()
			while batchDone < batchSize and os.clock() - bt0 < 20 do
				task.wait(0.1)
			end
			idx = batchEnd + 1
		end

		folder:Destroy()
		overlayStat.Text = "Ready"
		task.wait(0.25)
		overlay.Visible = false
	end)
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
	end)
	setV(DeckConfig.DefaultVolume)
	if valLbl then
		valLbl.Text = tostring(math.floor(DeckConfig.DefaultVolume * 100 + 0.5))
	end
	volSetters[deckIdx] = setV
	volDragging[deckIdx] = isDragging
end

local function updateFXBtn(panel, btnName, isOn)
	local btn = panel:FindFirstChild(btnName)
	if not btn then
		return
	end
	if isOn then
		btn.BackgroundColor3 = COL.bgFX
		btn.TextColor3 = COL.textFX
	else
		btn.BackgroundColor3 = COL.bg
		btn.TextColor3 = COL.textDim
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
			table.insert(metaParts, s.bpm .. " BPM")
		end
		if s.trackKey then
			table.insert(metaParts, "Key " .. s.trackKey)
		end
		info.TrackMeta.Text = #metaParts > 0 and table.concat(metaParts, "  ·  ") or "---"
		local wd = waveData[deckIdx]
		if wd then
			local audioPlayer = djAudioFolder and djAudioFolder:FindFirstChild("Deck" .. deckIdx .. "_Player")
			if audioPlayer then
				local curAsset = audioPlayer.AssetId
				if curAsset ~= "" and curAsset ~= wd.assetId then
					wd.assetId = curAsset
					generateWaveform(deckIdx, audioPlayer)
				end
			end
		end
		local ts = info:FindFirstChild("Timestamp")
		if ts and not seekDragging[deckIdx] then
			ts.Text = fmtTime(s.timePosition) .. " / " .. fmtTime(s.duration)
		end
		local badge = info:FindFirstChild("Badge")
		if badge then
			if s.isPlaying then
				badge.Text = "LIVE"
				badge.BackgroundColor3 = Color3.fromRGB(30, 80, 40)
				badge.TextColor3 = Color3.fromRGB(100, 255, 140)
			else
				badge.Text = "CUED"
				badge.BackgroundColor3 = Color3.fromRGB(70, 60, 20)
				badge.TextColor3 = Color3.fromRGB(255, 200, 80)
			end
		end
	end
	local pb = panel:FindFirstChild("PlayBtn")
	if pb then
		pb.Text = s.isPlaying and "|| Pause" or "> Play"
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

local function applyLibrary()
	local encoded = DJ_StateSync:GetAttribute("Library")
	if type(encoded) ~= "string" then
		return
	end
	local library = HttpService:JSONDecode(encoded)
	local changed = (#library ~= #trackLibrary)
	if not changed then
		for i, t in library do
			if not trackLibrary[i] or trackLibrary[i].name ~= t.name then
				changed = true
				break
			end
		end
	end
	if changed then
		trackLibrary = library
		rebuildCrateGrid()
		if browserView == "tracks" then
			refreshBrowser()
		end
	end
end

DJ_StateSync:GetAttributeChangedSignal("Library"):Connect(applyLibrary)
applyLibrary()

DJ_StateSync.OnClientEvent:Connect(function(st)
	updateDeckDisplay(d1Panel, 1, st.deck1)
	updateDeckDisplay(d2Panel, 2, st.deck2)
	if not xfDragging and st.xfPos then
		setXFVisual(st.xfPos)
	end
end)

DJ_Crates.OnClientEvent:Connect(function(list)
	if type(list) ~= "table" then
		return
	end
	crates = list
	rebuildCrateGrid()
	if browserView == "tracks" then
		refreshBrowser()
	end
	if cratePicker and cratePicker.Visible then
		rebuildPickerOptions()
	end
end)

DJ_Action.OnClientEvent:Connect(function(args)
	if type(args) ~= "table" then
		return
	end
	if args.action == "TakeoverGranted" then
		script.Parent.Enabled = true
		task.spawn(function()
			local t0 = os.clock()
			while #trackLibrary == 0 and os.clock() - t0 < 5 do
				task.wait(0.1)
			end
			preloadAllWaveforms()
		end)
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

local renderToggle = 1
RunService.RenderStepped:Connect(function()
	renderToggle = (renderToggle == 1) and 2 or 1
	local deckIdx = renderToggle
	local wd = waveData[deckIdx]
	if wd and wd.duration and wd.duration > 0 and (wd.samples or wd.fallback) then
		local playRel
		if wd.scrubRel ~= nil then
			playRel = wd.scrubRel
		elseif wd.pendingSeek ~= nil then
			local ap = djAudioFolder and djAudioFolder:FindFirstChild("Deck" .. deckIdx .. "_Player")
			local pos = ap and ap.TimePosition or 0
			local liveRel = math.clamp(pos / wd.duration, 0, 1)
			if math.abs(liveRel - wd.pendingSeek) < 0.01 or (os.clock() - wd.pendingSince) > 0.6 then
				wd.pendingSeek = nil
				playRel = liveRel
			else
				playRel = wd.pendingSeek
			end
		else
			local ap = djAudioFolder and djAudioFolder:FindFirstChild("Deck" .. deckIdx .. "_Player")
			local pos = ap and ap.TimePosition or 0
			playRel = math.clamp(pos / wd.duration, 0, 1)
		end
		local lastRel = wd.lastRenderRel
		local pixelStep = (WINDOW_SECONDS / wd.duration) / WAVE_W
		if lastRel == nil or math.abs(playRel - lastRel) >= pixelStep * 0.5 then
			wd.lastRenderRel = playRel
			renderWaveform(deckIdx, playRel)
		end
	end
end)

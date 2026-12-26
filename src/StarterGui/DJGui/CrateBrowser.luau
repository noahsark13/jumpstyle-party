local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).Suggestions
local BoothTheme = require(script.Parent:WaitForChild("BoothTheme"))
local Colors = BoothTheme.Colors
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local DJ_StateSync = remotes:WaitForChild("DJ_StateSync")
local DJ_Suggest = remotes:WaitForChild("DJ_Suggest")
local DJ_Crates = remotes:WaitForChild("DJ_Crates")

local SUGGESTED = "\0Suggested"

export type BindRow = (row: Frame, trackIndex: number, markPlayed: () -> ()) -> ()

local CrateBrowser = {}

local function fireCrate(args)
	DJ_Crates:FireServer(args)
end

function CrateBrowser.formatBpm(bpm: number): string
	local rounded = math.floor(bpm * 10 + 0.5) / 10
	return (if rounded % 1 == 0 then tostring(rounded) else string.format("%.1f", rounded)) .. " BPM"
end

function CrateBrowser.new(browser: Frame, bindRow: BindRow)
	local trackLibrary = {}
	local playedTracks = {}
	local NAME_UNPLAYED = Colors.White
	local NAME_PLAYED = Colors.Muted

	local crates = {}
	local suggested = {}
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
		elseif selectedCrate == SUGGESTED then
			return table.clone(suggested)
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
		local useSavedOrder = (isCustom or selectedCrate == SUGGESTED) and manualSort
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
			local addBtn = row:FindFirstChild("AddBtn")
			local grab = row:FindFirstChild("GrabHandle")
			if nameLbl then
				nameLbl.Text = t.name or ("Track " .. tostring(string.match(t.id or "", "%d+") or "?"))
				nameLbl.TextColor3 = playedTracks[idx] and NAME_PLAYED or NAME_UNPLAYED
			end
			if metaLbl then
				local parts = {}
				if t.bpm then
					table.insert(parts, CrateBrowser.formatBpm(t.bpm))
				end
				if t.key then
					table.insert(parts, t.key)
				end
				metaLbl.Text = #parts > 0 and table.concat(parts, "  ·  ") or "--"
			end
			bindRow(row, idx, function()
				playedTracks[idx] = true
				if nameLbl then
					nameLbl.TextColor3 = NAME_PLAYED
				end
			end)
			if addBtn then
				addBtn.MouseButton1Click:Connect(function()
					openCratePicker(idx)
				end)
			end
			if grab then
				local canReorder = isCustom and manualSort
				grab.Visible = canReorder
				if reorderArmedIdx == idx then
					row.BackgroundColor3 = Colors.Selected
					BoothTheme.toggle(grab, true)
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
			BoothTheme.select(sb.btn, sb.mode == mode)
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
		if #suggested > 0 then
			table.insert(entries, 1, {
				key = SUGGESTED,
				label = Config.CrateName,
				count = #suggested,
				icon = DEFAULT_CRATE_ICON,
				custom = false,
			})
		end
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
				local hasImage = e.icon ~= nil and e.icon ~= ""
				icon.Image = if hasImage then e.icon else ""
				icon.Initial.Visible = not hasImage
				icon.Initial.Text = string.upper(string.sub(e.label, 1, 1))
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
					local idleBackground = del.BackgroundColor3
					del.MouseButton1Click:Connect(function()
						if not armed then
							armed = true
							del.Text = "?"
							del.BackgroundColor3 = Colors.Danger
							resetToken += 1
							local myToken = resetToken
							task.delay(2.5, function()
								if myToken == resetToken and armed then
									armed = false
									del.Text = "\u{1F5D1}"
									del.BackgroundColor3 = idleBackground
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
						BoothTheme.select(sb.btn, false)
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
				opt.TextColor3 = if inCrate then Colors.White else Colors.ButtonText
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
			hint.TextColor3 = Colors.Muted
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

	local function readSuggested()
		local encoded = DJ_Suggest:GetAttribute("State")
		if type(encoded) ~= "string" then
			return
		end
		suggested = {}
		for _, suggestion in HttpService:JSONDecode(encoded).list do
			table.insert(suggested, suggestion.index)
		end
		rebuildCrateGrid()
		if browserView == "tracks" and selectedCrate == SUGGESTED then
			refreshBrowser()
		end
	end
	DJ_Suggest:GetAttributeChangedSignal("State"):Connect(readSuggested)
	readSuggested()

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

	return {
		library = function()
			return trackLibrary
		end,
	}
end

return CrateBrowser

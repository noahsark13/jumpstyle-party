local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LightingConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lighting"))
local LightingTypes = require(ReplicatedStorage:WaitForChild("Lighting"):WaitForChild("LightingTypes"))
local BeamConfig = LightingConfig.Beam
local GroupHighlightConfig = LightingConfig.GroupHighlight
local lightingEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_Lighting")

local root = script.Parent:WaitForChild("Root")
local titleBar = root:WaitForChild("TitleBar")
local panel = root:WaitForChild("LightingPanel")
local templates = panel:WaitForChild("Templates")

local tabAudio = titleBar:WaitForChild("TabAudio")
local tabLights = titleBar:WaitForChild("TabLights")

local audioViewElements = {
	root:WaitForChild("Deck1"),
	root:WaitForChild("Deck2"),
	root:WaitForChild("CrossfaderPanel"),
	root:WaitForChild("TrackBrowser"),
}

local controls = LightingTypes.defaultControls()

local ECHO_GUARD_SECONDS = 0.35
local lastEditAt = 0

local function sendRequest(key, value)
	lightingEvent:FireServer({ kind = "control", key = key, value = value })
end

local function sendControl(key, value)
	lastEditAt = os.clock()
	sendRequest(key, value)
end

local COLOR = {
	tabActiveBg = Color3.fromRGB(30, 60, 90),
	tabActiveText = Color3.fromRGB(100, 180, 255),
	tabIdleBg = Color3.fromRGB(30, 30, 38),
	tabIdleText = Color3.fromRGB(160, 160, 175),

	toggleOnBg = Color3.fromRGB(30, 65, 45),
	toggleOnText = Color3.fromRGB(120, 255, 170),
	toggleOffBg = Color3.fromRGB(40, 40, 52),
	toggleOffText = Color3.fromRGB(200, 200, 215),

	unisonOnBg = Color3.fromRGB(35, 55, 90),
	lightsOffOnBg = Color3.fromRGB(95, 65, 20),
	blackoutOnBg = Color3.fromRGB(90, 30, 30),
	strobeOnBg = Color3.fromRGB(120, 120, 130),
}

local function setTab(which)
	local lightsActive = (which == "lights")

	panel.Visible = lightsActive
	for _, element in ipairs(audioViewElements) do
		element.Visible = not lightsActive
	end

	tabAudio.BackgroundColor3 = lightsActive and COLOR.tabIdleBg or COLOR.tabActiveBg
	tabAudio.TextColor3 = lightsActive and COLOR.tabIdleText or COLOR.tabActiveText
	tabLights.BackgroundColor3 = lightsActive and COLOR.tabActiveBg or COLOR.tabIdleBg
	tabLights.TextColor3 = lightsActive and COLOR.tabActiveText or COLOR.tabIdleText
end

tabAudio.MouseButton1Click:Connect(function()
	setTab("audio")
end)
tabLights.MouseButton1Click:Connect(function()
	setTab("lights")
end)

local paletteRow = panel:WaitForChild("Palette"):WaitForChild("Cards")
local paletteCards = {}

local function highlightPalette(activeIndex)
	for index, entry in ipairs(paletteCards) do
		entry.stroke.Transparency = (index == activeIndex) and 0 or 1
	end
end

local function buildPaletteCard(index, paletteDef)
	local card = templates.PaletteCard:Clone()
	card.Name = "Pal_" .. index
	card.LayoutOrder = index
	card.Visible = true
	card.PaletteName.Text = paletteDef.name

	local colorCount = #paletteDef.colors
	for colorIndex, color in paletteDef.colors do
		local stripe = templates.Stripe:Clone()
		stripe.Size = UDim2.fromScale(1 / colorCount, 1)
		stripe.BackgroundColor3 = color
		stripe.LayoutOrder = colorIndex
		stripe.Visible = true
		stripe.Parent = card.Stripes
	end
	card.Parent = paletteRow

	card.MouseButton1Click:Connect(function()
		controls.paletteIndex = index
		highlightPalette(index)
		sendControl("paletteIndex", index)
	end)

	paletteCards[index] = { card = card, stroke = card.UIStroke }
end

local function buildPalettes()
	for _, child in ipairs(paletteRow:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	paletteCards = {}

	for index, paletteDef in ipairs(LightingTypes.Palettes) do
		buildPaletteCard(index, paletteDef)
	end

	highlightPalette(controls.paletteIndex)
end
buildPalettes()

local RESET_TOLERANCE = 0.01
local GRAB_MARGIN_PX = 3
local HANDLE_IDLE = Color3.fromRGB(190, 205, 255)
local HANDLE_ACTIVE = Color3.fromRGB(255, 255, 255)
local defaults = LightingTypes.defaultControls()

local function bindFader(fader, minValue, maxValue, formatValue, onChange, neutral: number)
	local track = fader:WaitForChild("Track")
	local fill = track:WaitForChild("Fill")
	local handle = track:WaitForChild("Handle")
	local valueLabel = fader:WaitForChild("Value")
	local resetButton = fader:WaitForChild("Reset")
	local hit = fader:WaitForChild("Hit")
	local dragInput: InputObject? = nil
	local grabOffset = 0

	local function setVisual(value)
		local t = math.clamp((value - minValue) / (maxValue - minValue), 0, 1)
		fill.Size = UDim2.fromScale(1, t)
		handle.Position = UDim2.fromScale(0.5, 1 - t)
		valueLabel.Text = formatValue(value)
		resetButton.Visible = math.abs(value - neutral) > (maxValue - minValue) * RESET_TOLERANCE
	end

	local function moveTo(pointerY: number)
		local rel = math.clamp((pointerY - grabOffset - track.AbsolutePosition.Y) / track.AbsoluteSize.Y, 0, 1)
		local value = minValue + (maxValue - minValue) * (1 - rel)
		setVisual(value)
		onChange(value)
	end

	local function release()
		dragInput = nil
		handle.BackgroundColor3 = HANDLE_IDLE
	end

	resetButton.MouseButton1Click:Connect(function()
		setVisual(neutral)
		onChange(neutral)
	end)

	hit.InputBegan:Connect(function(input)
		local isTouch = input.UserInputType == Enum.UserInputType.Touch
		if dragInput or not (isTouch or input.UserInputType == Enum.UserInputType.MouseButton1) then
			return
		end
		dragInput = input
		handle.BackgroundColor3 = HANDLE_ACTIVE

		local fromHandle = input.Position.Y - (handle.AbsolutePosition.Y + handle.AbsoluteSize.Y / 2)
		if math.abs(fromHandle) <= handle.AbsoluteSize.Y / 2 + GRAB_MARGIN_PX then
			grabOffset = fromHandle
		else
			grabOffset = 0
			moveTo(input.Position.Y)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input == dragInput then
			release()
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		local held = dragInput
		if not held then
			return
		end
		if held.UserInputType == Enum.UserInputType.Touch then
			if input == held then
				moveTo(input.Position.Y)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseMovement then
			moveTo(input.Position.Y)
		end
	end)

	return function(value)
		if not dragInput then
			setVisual(value)
		end
	end
end

local middle = panel:WaitForChild("Middle")
local beamFaders = middle:WaitForChild("Beams"):WaitForChild("Faders")
local movementSection = middle:WaitForChild("Movement")
local movementFaders = movementSection:WaitForChild("Faders")
local lasersSection = middle:WaitForChild("Lasers")
local laserFaders = lasersSection:WaitForChild("Faders")
local pads = panel:WaitForChild("Pads")
local holdPads = pads:WaitForChild("Hold")
local runPads = pads:WaitForChild("Run")
local airPads = pads:WaitForChild("Air")

local function formatPercent(value)
	return tostring(math.floor(value * 100 + 0.5))
end

local setIntensity = bindFader(beamFaders:WaitForChild("FaderIntensity"), 0, 1, formatPercent, function(value)
	controls.energy = value
	sendControl("energy", value)
end, defaults.energy)
setIntensity(controls.energy)

local setSpeed = bindFader(movementFaders:WaitForChild("FaderSpeed"), 0, 3, function(value)
	return string.format("x%.1f", value)
end, function(value)
	controls.speed = value
	sendControl("speed", value)
end, defaults.speed)
setSpeed(controls.speed)

local function widthToRange(width)
	return -width, width
end

local function rangeToWidth(low, high)
	return math.max(math.abs(low), math.abs(high))
end

local setWidth = bindFader(movementFaders:WaitForChild("FaderWidth"), 0, 1, formatPercent, function(value)
	local low, high = widthToRange(value)
	controls.panMin = low
	controls.panMax = high
	sendControl("panRange", { min = low, max = high })
end, rangeToWidth(defaults.panMin, defaults.panMax))

local setHeight = bindFader(movementFaders:WaitForChild("FaderHeight"), 0, 1, formatPercent, function(value)
	local low, high = widthToRange(value)
	controls.tiltMin = low
	controls.tiltMax = high
	sendControl("tiltRange", { min = low, max = high })
end, rangeToWidth(defaults.tiltMin, defaults.tiltMax))

setWidth(rangeToWidth(controls.panMin, controls.panMax))
setHeight(rangeToWidth(controls.tiltMin, controls.tiltMax))

local BEAM_SPREAD_MAX = BeamConfig.MaxSpread
local setBeamSpread = bindFader(beamFaders:WaitForChild("FaderBeam"), 0, BEAM_SPREAD_MAX, function(value)
	return tostring(math.floor(value / BEAM_SPREAD_MAX * 100 + 0.5))
end, function(value)
	controls.beamSpread = value
	sendControl("beamSpread", value)
end, defaults.beamSpread)
setBeamSpread(controls.beamSpread)

local movementToggles = movementSection:WaitForChild("Toggles")
local toggleStyles = {}

local function styleToggle(button, on, onBackground)
	button.BackgroundColor3 = on and (onBackground or COLOR.toggleOnBg) or COLOR.toggleOffBg
	local text = button:FindFirstChild("Title") or button
	text.TextColor3 = on and COLOR.toggleOnText or COLOR.toggleOffText
end

local function bindToggle(container, buttonName, key, onBackground)
	local button = container:WaitForChild(buttonName)
	toggleStyles[key] = { button = button, onBackground = onBackground }
	styleToggle(button, controls[key], onBackground)
	button.MouseButton1Click:Connect(function()
		controls[key] = not controls[key]
		styleToggle(button, controls[key], onBackground)
		local swapped = LightingTypes.Swaps[key]
		if swapped and controls[key] then
			controls[swapped] = false
			local other = toggleStyles[swapped]
			styleToggle(other.button, false, other.onBackground)
		end
		sendControl(key, controls[key])
	end)
	return button
end

bindToggle(movementToggles, "ToggleBpmSync", "bpmSync")
bindToggle(movementToggles, "ToggleUnison", "unison", COLOR.unisonOnBg)
bindToggle(airPads, "ToggleSmoke", "smoke")
bindToggle(airPads, "ToggleBubbles", "bubbles")
bindToggle(runPads, "ToggleStrobe", "strobe", COLOR.strobeOnBg)
bindToggle(runPads, "ToggleSequence", "sequence", COLOR.unisonOnBg)

local function bindHold(button, key, onBackground)
	local hold = { held = false }

	function hold.set(held: boolean)
		if hold.held == held then
			return
		end
		hold.held = held
		controls[key] = held
		styleToggle(button, held, onBackground)
		sendControl(key, held)
	end

	button.MouseButton1Down:Connect(function()
		hold.set(true)
	end)
	button.MouseButton1Up:Connect(function()
		hold.set(false)
	end)
	button.MouseLeave:Connect(function()
		hold.set(false)
	end)
	return hold
end

local djControls = script.Parent:WaitForChild("DJControls")

local blackoutButton = holdPads:WaitForChild("ToggleBlackout")
local blackoutHold = bindHold(blackoutButton, "blackout", COLOR.blackoutOnBg)
local blackoutAction = djControls:WaitForChild("Blackout")
blackoutAction.Pressed:Connect(function()
	if not UserInputService:GetFocusedTextBox() then
		blackoutHold.set(true)
	end
end)
blackoutAction.Released:Connect(function()
	blackoutHold.set(false)
end)

local confettiButton = airPads:WaitForChild("ToggleConfetti")
local confettiTitle = confettiButton:WaitForChild("Title")
confettiButton.MouseButton1Click:Connect(function()
	sendControl("confetti", true)

	confettiButton.BackgroundColor3 = Color3.fromRGB(90, 70, 30)
	confettiTitle.TextColor3 = Color3.fromRGB(255, 220, 120)
	task.delay(0.15, function()
		confettiButton.BackgroundColor3 = COLOR.toggleOffBg
		confettiTitle.TextColor3 = COLOR.toggleOffText
	end)
end)

local groupRow = panel:WaitForChild("Groups"):WaitForChild("List")
local groupEmptyHint = groupRow:WaitForChild("EmptyHint")
local groupCards = {}
local masterCard = nil

local function everyGroup(field): boolean
	for name in groupCards do
		local groupState = controls.groups[name]
		if not (groupState and groupState[field]) then
			return false
		end
	end
	return next(groupCards) ~= nil
end

local function anyGroupOn(): boolean
	for _, groupState in controls.groups do
		if groupState.on then
			return true
		end
	end
	return false
end

local function styleMasterCard()
	if not masterCard then
		return
	end
	local dark = not anyGroupOn()
	styleToggle(masterCard.Power, dark, COLOR.lightsOffOnBg)
	masterCard.Power.Text = if dark then "ALL ON" else "ALL OFF"
	styleToggle(masterCard.Flash, everyGroup("flash"), COLOR.strobeOnBg)
end

local hoveredGroup: string? = nil
local groupHighlights = {}

local function groupAdornees(name)
	local rig = Workspace:FindFirstChild("LightingRig")
	if not rig then
		return {}
	end

	local byParent = {}
	local parents = {}
	for _, model in rig:GetDescendants() do
		if model:IsA("Model") and model:GetAttribute("FixtureType") then
			local parent = model.Parent
			local entry = byParent[parent]
			if not entry then
				entry = { parent = parent, inGroup = {}, others = 0 }
				byParent[parent] = entry
				table.insert(parents, entry)
			end
			if LightingTypes.attr(model, "Group") == name then
				table.insert(entry.inGroup, model)
			else
				entry.others += 1
			end
		end
	end

	local adornees = {}
	for _, entry in parents do
		if #entry.inGroup > 0 then
			if entry.others == 0 and entry.parent:IsA("Model") then
				table.insert(adornees, entry.parent)
			else
				table.move(entry.inGroup, 1, #entry.inGroup, #adornees + 1, adornees)
			end
		end
	end
	return adornees
end

local function setHoveredGroup(name: string?)
	if hoveredGroup == name then
		return
	end
	hoveredGroup = name

	for _, highlight in groupHighlights do
		highlight:Destroy()
	end
	groupHighlights = {}

	for groupName, card in groupCards do
		card.Hover.Transparency = if groupName == name then 0 else 1
	end

	if not name then
		return
	end
	for index, adornee in groupAdornees(name) do
		if index > GroupHighlightConfig.MaxAdornees then
			break
		end
		local highlight = templates.GroupHighlight:Clone()
		highlight.Adornee = adornee
		highlight.Enabled = true
		highlight.Parent = Workspace.CurrentCamera
		table.insert(groupHighlights, highlight)
	end
end

local function styleGroupCard(card, groupState)
	styleToggle(card.Power, groupState.on)
	styleToggle(card.Flash, groupState.flash, COLOR.strobeOnBg)
end

local function bindGroupField(card, button, name, field)
	button.MouseButton1Click:Connect(function()
		local groupState = controls.groups[name]
		if not groupState then
			return
		end
		groupState[field] = not groupState[field]
		if field == "on" and groupState.on then
			groupState.flash = false
		end
		styleGroupCard(card, groupState)
		styleMasterCard()
		sendControl("group", { name = name, [field] = groupState[field] })
	end)
end

local function setEveryFlash(on: boolean)
	for name, card in groupCards do
		controls.groups[name].flash = on
		styleGroupCard(card, controls.groups[name])
		sendControl("group", { name = name, flash = on })
	end
	styleMasterCard()
end

local function buildMasterCard(size)
	local card = templates.GroupCard:Clone()
	card.Name = "AllGroups"
	card.LayoutOrder = 0
	card.Visible = true
	card.Size = size
	card.Flash.Text = "FLASH ALL"
	card.Parent = groupRow
	card.Power.MouseButton1Click:Connect(function()
		sendRequest("lightsOff", true)
	end)
	card.Flash.MouseButton1Click:Connect(function()
		setEveryFlash(not everyGroup("flash"))
	end)
	return card
end

local function buildGroupCards()
	setHoveredGroup(nil)
	if masterCard then
		masterCard:Destroy()
		masterCard = nil
	end
	for _, card in groupCards do
		card:Destroy()
	end
	groupCards = {}

	local rig = Workspace:FindFirstChild("LightingRig")
	local groups = if rig then LightingTypes.rigGroups(rig) else {}
	groupEmptyHint.Visible = (#groups == 0)

	local count = #groups + 1
	local gap = groupRow.UIListLayout.Padding.Offset
	local cardSize = UDim2.new(1 / count, -gap * (count - 1) / count, 1, 0)
	if #groups > 0 then
		masterCard = buildMasterCard(cardSize)
	end

	for index, entry in groups do
		local name = entry.name
		if not controls.groups[name] then
			controls.groups[name] = { on = entry.on, flash = entry.flash and not entry.on }
		end

		local card = templates.GroupCard:Clone()
		card.Name = "Group_" .. name
		card.LayoutOrder = index
		card.Visible = true
		card.Size = cardSize
		card.Power.Text = string.upper(name)
		card.Parent = groupRow

		styleGroupCard(card, controls.groups[name])
		bindGroupField(card, card.Power, name, "on")
		bindGroupField(card, card.Flash, name, "flash")
		card.MouseEnter:Connect(function()
			setHoveredGroup(name)
		end)
		card.MouseLeave:Connect(function()
			if hoveredGroup == name then
				setHoveredGroup(nil)
			end
		end)

		groupCards[name] = card
	end
	styleMasterCard()
end
buildGroupCards()

local function clearHoverWhenHidden()
	if not (panel.Visible and root.Visible and script.Parent.Enabled) then
		setHoveredGroup(nil)
	end
end
panel:GetPropertyChangedSignal("Visible"):Connect(clearHoverWhenHidden)
root:GetPropertyChangedSignal("Visible"):Connect(clearHoverWhenHidden)
script.Parent:GetPropertyChangedSignal("Enabled"):Connect(clearHoverWhenHidden)

local groupRebuildPending = false
local function scheduleGroupRebuild()
	if groupRebuildPending then
		return
	end
	groupRebuildPending = true
	task.delay(0.2, function()
		groupRebuildPending = false
		buildGroupCards()
	end)
end

local rig = Workspace:FindFirstChild("LightingRig")
if rig then
	rig.DescendantAdded:Connect(scheduleGroupRebuild)
	rig.DescendantRemoving:Connect(scheduleGroupRebuild)
end

local function sendLaser(partial)
	sendControl("laser", partial)
end

local laserModeRow = lasersSection:WaitForChild("Modes")
local modeButtons = {
	fan = laserModeRow:WaitForChild("ModeFan"),
	cone = laserModeRow:WaitForChild("ModeCone"),
	random = laserModeRow:WaitForChild("ModeRandom"),
}

local function styleLaserMode()
	local active = controls.laser.pattern
	for pattern, button in pairs(modeButtons) do
		local on = (pattern == active)
		button.BackgroundColor3 = on and COLOR.tabActiveBg or COLOR.toggleOffBg
		button.TextColor3 = on and COLOR.tabActiveText or COLOR.toggleOffText
	end
end

for pattern, button in pairs(modeButtons) do
	button.MouseButton1Click:Connect(function()
		controls.laser.pattern = pattern
		styleLaserMode()
		sendLaser({ pattern = pattern })
	end)
end
styleLaserMode()

local LASER_SPREAD_MAX = 1.2
local setLaserSize = bindFader(laserFaders:WaitForChild("FaderLaserSize"), 0, LASER_SPREAD_MAX, function(value)
	return tostring(math.floor(value / LASER_SPREAD_MAX * 100 + 0.5))
end, function(value)
	controls.laser.spread = value
	sendLaser({ spread = value })
end, defaults.laser.spread)
setLaserSize(controls.laser.spread)

local LASER_WIDTH_MIN, LASER_WIDTH_MAX = 0.05, 1.0
local setLaserWidth = bindFader(
	laserFaders:WaitForChild("FaderLaserWidth"),
	LASER_WIDTH_MIN,
	LASER_WIDTH_MAX,
	function(value)
		return tostring(math.floor((value - LASER_WIDTH_MIN) / (LASER_WIDTH_MAX - LASER_WIDTH_MIN) * 100 + 0.5))
	end,
	function(value)
		controls.laser.beamWidth = value
		sendLaser({ beamWidth = value })
	end,
	defaults.laser.beamWidth
)
setLaserWidth(controls.laser.beamWidth)

local latestControls = nil
local applyScheduled = false

local function applyLatest()
	applyScheduled = false
	local wait = ECHO_GUARD_SECONDS - (os.clock() - lastEditAt)
	if wait > 0 then
		applyScheduled = true
		task.delay(wait, applyLatest)
		return
	end

	controls = latestControls

	highlightPalette(controls.paletteIndex)
	setIntensity(controls.energy)
	setSpeed(controls.speed)

	for key, entry in toggleStyles do
		styleToggle(entry.button, controls[key], entry.onBackground)
	end

	if not blackoutHold.held then
		styleToggle(blackoutButton, controls.blackout, COLOR.blackoutOnBg)
	end

	for name, card in groupCards do
		local groupState = controls.groups[name]
		if groupState then
			styleGroupCard(card, groupState)
		end
	end
	styleMasterCard()

	styleLaserMode()
	setLaserSize(controls.laser.spread)
	setLaserWidth(controls.laser.beamWidth)
	setWidth(rangeToWidth(controls.panMin, controls.panMax))
	setHeight(rangeToWidth(controls.tiltMin, controls.tiltMax))
	setBeamSpread(controls.beamSpread)
end

lightingEvent.OnClientEvent:Connect(function(packet)
	if type(packet) ~= "table" or packet.kind ~= "state" or not packet.controls then
		return
	end
	latestControls = packet.controls
	if not applyScheduled then
		applyLatest()
	end
end)

setTab("audio")

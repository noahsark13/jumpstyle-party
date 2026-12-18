local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LightingTypes = require(ReplicatedStorage:WaitForChild("Lighting"):WaitForChild("LightingTypes"))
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

local function sendControl(key, value)
	lightingEvent:FireServer({ kind = "control", key = key, value = value })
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

local ROOT_HEIGHT = 440

local hidden = false

local function shownPosition()
	return UDim2.new(0.5, -370, 1, -(ROOT_HEIGHT + 20))
end

local function applyRootSize()
	root.Size = UDim2.new(root.Size.X.Scale, root.Size.X.Offset, 0, ROOT_HEIGHT)
	if not hidden then
		root.Position = shownPosition()
	end
end
applyRootSize()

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

local hideButton = titleBar:WaitForChild("HideBtn")
local peekTab = script.Parent:WaitForChild("PeekTab")

local SLIDE_TIME = 0.28
local SLIDE_TWEEN = TweenInfo.new(SLIDE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PEEK_HIDDEN_POS = UDim2.new(0.5, 0, 1, 28)
local PEEK_SHOWN_POS = UDim2.fromScale(0.5, 1)
local BOTTOM_REVEAL_PX = 60

local function hiddenRootPosition()
	return UDim2.new(0.5, -370, 1, 40)
end

local function tweenTo(object, position)
	TweenService:Create(object, SLIDE_TWEEN, { Position = position }):Play()
end

local function hidePanel()
	if hidden then
		return
	end
	hidden = true
	tweenTo(root, hiddenRootPosition())
end

local function showPanel()
	if not hidden then
		return
	end
	hidden = false
	tweenTo(root, shownPosition())
	tweenTo(peekTab, PEEK_HIDDEN_POS)
end

hideButton.MouseButton1Click:Connect(hidePanel)
peekTab.MouseButton1Click:Connect(showPanel)

local peekShown = false
RunService.RenderStepped:Connect(function()
	if not hidden then
		if peekShown then
			peekShown = false
			tweenTo(peekTab, PEEK_HIDDEN_POS)
		end
		return
	end

	local camera = Workspace.CurrentCamera
	local viewportHeight = camera and camera.ViewportSize.Y or 0
	local mouseY = UserInputService:GetMouseLocation().Y
	local nearBottom = (viewportHeight - mouseY) <= BOTTOM_REVEAL_PX

	if nearBottom and not peekShown then
		peekShown = true
		tweenTo(peekTab, PEEK_SHOWN_POS)
	elseif not nearBottom and peekShown then
		peekShown = false
		tweenTo(peekTab, PEEK_HIDDEN_POS)
	end
end)

local paletteRow = panel:WaitForChild("PaletteRow")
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
	card.PaletteName.Text = paletteDef.name

	local colorCount = #paletteDef.colors
	for colorIndex, color in paletteDef.colors do
		local stripe = templates.Stripe:Clone()
		stripe.Size = UDim2.fromScale(1 / colorCount, 1)
		stripe.BackgroundColor3 = color
		stripe.LayoutOrder = colorIndex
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

local function bindFader(fader, minValue, maxValue, formatValue, onChange)
	local track = fader:WaitForChild("Track")
	local fill = track:WaitForChild("Fill")
	local handle = track:WaitForChild("Handle")
	local valueLabel = fader:WaitForChild("Value")
	local dragging = false

	local function isPointerMove(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
	end

	local function setVisual(value)
		local t = math.clamp((value - minValue) / (maxValue - minValue), 0, 1)
		fill.Size = UDim2.fromScale(1, t)
		handle.Position = UDim2.fromScale(0.5, 1 - t)
		valueLabel.Text = formatValue(value)
	end

	handle.MouseButton1Down:Connect(function()
		dragging = true
	end)

	UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = false
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if not dragging or not isPointerMove(input) then
			return
		end
		local rel = math.clamp((input.Position.Y - track.AbsolutePosition.Y) / track.AbsoluteSize.Y, 0, 1)
		local value = minValue + (maxValue - minValue) * (1 - rel)
		setVisual(value)
		onChange(value)
	end)

	return function(value)
		if not dragging then
			setVisual(value)
		end
	end
end

local faderBank = panel:WaitForChild("FaderBank")

local function formatPercent(value)
	return tostring(math.floor(value * 100 + 0.5))
end

local setIntensity = bindFader(faderBank:WaitForChild("FaderIntensity"), 0, 1, formatPercent, function(value)
	controls.energy = value
	sendControl("energy", value)
end)
setIntensity(controls.energy)

local setSpeed = bindFader(faderBank:WaitForChild("FaderSpeed"), 0, 3, function(value)
	return string.format("x%.1f", value)
end, function(value)
	controls.speed = value
	sendControl("speed", value)
end)
setSpeed(controls.speed)

local function widthToRange(width)
	return -width, width
end

local function rangeToWidth(low, high)
	return math.max(math.abs(low), math.abs(high))
end

local setWidth = bindFader(faderBank:WaitForChild("FaderWidth"), 0, 1, formatPercent, function(value)
	local low, high = widthToRange(value)
	controls.panMin = low
	controls.panMax = high
	sendControl("panRange", { min = low, max = high })
end)

local setHeight = bindFader(faderBank:WaitForChild("FaderHeight"), 0, 1, formatPercent, function(value)
	local low, high = widthToRange(value)
	controls.tiltMin = low
	controls.tiltMax = high
	sendControl("tiltRange", { min = low, max = high })
end)

setWidth(rangeToWidth(controls.panMin, controls.panMax))
setHeight(rangeToWidth(controls.tiltMin, controls.tiltMax))

local toggleRow = panel:WaitForChild("ToggleRow")

local function styleToggle(button, on, onBackground)
	button.BackgroundColor3 = on and (onBackground or COLOR.toggleOnBg) or COLOR.toggleOffBg
	button.TextColor3 = on and COLOR.toggleOnText or COLOR.toggleOffText
end

local function bindToggle(buttonName, key, onBackground)
	local button = toggleRow:WaitForChild(buttonName)
	styleToggle(button, controls[key], onBackground)
	button.MouseButton1Click:Connect(function()
		controls[key] = not controls[key]
		styleToggle(button, controls[key], onBackground)
		sendControl(key, controls[key])
	end)
	return button
end

bindToggle("ToggleBpmSync", "bpmSync")
bindToggle("ToggleUnison", "unison", COLOR.unisonOnBg)
bindToggle("ToggleSmoke", "smoke")
bindToggle("ToggleBubbles", "bubbles")
bindToggle("ToggleLightsOff", "lightsOff", COLOR.lightsOffOnBg)
bindToggle("ToggleBlackout", "blackout", COLOR.blackoutOnBg)

local strobeButton = toggleRow:WaitForChild("ToggleStrobe")
local strobeHeld = false

local function strobeOn()
	if strobeHeld then
		return
	end
	strobeHeld = true
	controls.strobe = true
	styleToggle(strobeButton, true, COLOR.strobeOnBg)
	sendControl("strobe", true)
end

local function strobeOff()
	if not strobeHeld then
		return
	end
	strobeHeld = false
	controls.strobe = false
	styleToggle(strobeButton, false)
	sendControl("strobe", false)
end

strobeButton.MouseButton1Down:Connect(strobeOn)
strobeButton.MouseButton1Up:Connect(strobeOff)
strobeButton.MouseLeave:Connect(strobeOff)

local confettiButton = toggleRow:WaitForChild("ToggleConfetti")
confettiButton.MouseButton1Click:Connect(function()
	sendControl("confetti", true)

	confettiButton.BackgroundColor3 = Color3.fromRGB(90, 70, 30)
	confettiButton.TextColor3 = Color3.fromRGB(255, 220, 120)
	task.delay(0.15, function()
		confettiButton.BackgroundColor3 = COLOR.toggleOffBg
		confettiButton.TextColor3 = COLOR.toggleOffText
	end)
end)

local groupRow = panel:WaitForChild("GroupRow")
local groupEmptyHint = groupRow:WaitForChild("EmptyHint")
local groupButtons = {}

local function discoverGroups()
	local seen, names = {}, {}
	local rig = Workspace:FindFirstChild("LightingRig")
	if rig then
		for _, model in ipairs(rig:GetDescendants()) do
			if model:IsA("Model") and model:GetAttribute("FixtureType") then
				local group = model:GetAttribute("Group")
				if type(group) == "string" and group ~= "" and not seen[group] then
					seen[group] = true
					table.insert(names, group)
				end
			end
		end
	end
	table.sort(names)
	return names
end

local function styleGroupButton(button, on)
	button.BackgroundColor3 = on and Color3.fromRGB(35, 75, 55) or COLOR.toggleOffBg
	button.TextColor3 = on and Color3.fromRGB(120, 255, 180) or COLOR.toggleOffText
end

local function isGroupOn(name)
	return controls.groups[name] == true
end

local function buildGroupButtons()
	for _, button in groupButtons do
		button:Destroy()
	end
	groupButtons = {}

	local groups = discoverGroups()
	groupEmptyHint.Visible = (#groups == 0)

	for index, name in ipairs(groups) do
		local button = templates.GroupButton:Clone()
		button.Name = "Group_" .. name
		button.Text = name
		button.LayoutOrder = index
		button.Parent = groupRow

		styleGroupButton(button, isGroupOn(name))

		button.MouseButton1Click:Connect(function()
			local newOn = not isGroupOn(name)
			controls.groups[name] = newOn
			styleGroupButton(button, newOn)
			lightingEvent:FireServer({
				kind = "control",
				key = "group",
				value = { name = name, on = newOn },
			})
		end)

		groupButtons[name] = button
	end
end
buildGroupButtons()

local groupRebuildPending = false
local function scheduleGroupRebuild()
	if groupRebuildPending then
		return
	end
	groupRebuildPending = true
	task.delay(0.2, function()
		groupRebuildPending = false
		buildGroupButtons()
	end)
end

local rig = Workspace:FindFirstChild("LightingRig")
if rig then
	rig.DescendantAdded:Connect(scheduleGroupRebuild)
	rig.DescendantRemoving:Connect(scheduleGroupRebuild)
end

local function sendLaser(partial)
	lightingEvent:FireServer({ kind = "control", key = "laser", value = partial })
end

local laserModeRow = panel:WaitForChild("LaserModeRow")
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
local setLaserSize = bindFader(faderBank:WaitForChild("FaderLaserSize"), 0, LASER_SPREAD_MAX, function(value)
	return tostring(math.floor(value / LASER_SPREAD_MAX * 100 + 0.5))
end, function(value)
	controls.laser.spread = value
	sendLaser({ spread = value })
end)
setLaserSize(controls.laser.spread)

local LASER_WIDTH_MIN, LASER_WIDTH_MAX = 0.05, 1.0
local setLaserWidth = bindFader(
	faderBank:WaitForChild("FaderLaserWidth"),
	LASER_WIDTH_MIN,
	LASER_WIDTH_MAX,
	function(value)
		return tostring(math.floor((value - LASER_WIDTH_MIN) / (LASER_WIDTH_MAX - LASER_WIDTH_MIN) * 100 + 0.5))
	end,
	function(value)
		controls.laser.beamWidth = value
		sendLaser({ beamWidth = value })
	end
)
setLaserWidth(controls.laser.beamWidth)

lightingEvent.OnClientEvent:Connect(function(packet)
	if type(packet) ~= "table" or packet.kind ~= "state" or not packet.controls then
		return
	end

	controls = packet.controls

	highlightPalette(controls.paletteIndex)
	setIntensity(controls.energy)
	setSpeed(controls.speed)

	styleToggle(toggleRow:WaitForChild("ToggleBpmSync"), controls.bpmSync)
	styleToggle(toggleRow:WaitForChild("ToggleUnison"), controls.unison, COLOR.unisonOnBg)
	styleToggle(toggleRow:WaitForChild("ToggleSmoke"), controls.smoke)
	styleToggle(toggleRow:WaitForChild("ToggleBubbles"), controls.bubbles)
	styleToggle(toggleRow:WaitForChild("ToggleLightsOff"), controls.lightsOff, COLOR.lightsOffOnBg)
	styleToggle(toggleRow:WaitForChild("ToggleBlackout"), controls.blackout, COLOR.blackoutOnBg)

	if not strobeHeld then
		styleToggle(strobeButton, controls.strobe, COLOR.strobeOnBg)
	end

	for name, button in groupButtons do
		styleGroupButton(button, controls.groups[name] == true)
	end

	styleLaserMode()
	setLaserSize(controls.laser.spread)
	setLaserWidth(controls.laser.beamWidth)
	setWidth(rangeToWidth(controls.panMin, controls.panMax))
	setHeight(rangeToWidth(controls.tiltMin, controls.tiltMax))
end)

setTab("audio")

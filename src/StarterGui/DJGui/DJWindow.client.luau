local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local WindowConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).Window

local gui = script.Parent
local root = gui:WaitForChild("Root")
local rootScale = root:WaitForChild("UIScale")
local titleBar = root:WaitForChild("TitleBar")
local hideButton = titleBar:WaitForChild("HideBtn")
local moveDetector = titleBar:WaitForChild("MoveDetector")
local trackBrowser = root:WaitForChild("TrackBrowser")
local crossfader = root:WaitForChild("CrossfaderPanel")
local peekTab = gui:WaitForChild("PeekTab")

local SCREEN_MARGIN = 20
local TITLE_BAR_HEIGHT = titleBar.Size.Y.Offset
local KEEP_ON_SCREEN_PX = 80
local HIDDEN_DROP_PX = 40
local BOTTOM_REVEAL_PX = 60
local HANDLE_HOVER_TRANSPARENCY = 0.6
local SLIDE_TWEEN = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PEEK_HIDDEN_POS = UDim2.new(0.5, 0, 1, 28)
local PEEK_SHOWN_POS = UDim2.fromScale(0.5, 1)

local MIN_SIZE = Vector2.new(root.Size.X.Offset, root.Size.Y.Offset)

type Rule = { instance: GuiObject, position: UDim2, size: UDim2, grow: Vector2, move: Vector2 }
local rules: { Rule } = {}

local function addRule(instance: GuiObject, grow: Vector2, move: Vector2)
	table.insert(
		rules,
		{ instance = instance, position = instance.Position, size = instance.Size, grow = grow, move = move }
	)
end

addRule(trackBrowser, Vector2.one, Vector2.zero)
addRule(crossfader, Vector2.zero, Vector2.yAxis)
for _, deckName in { "Deck1", "Deck2" } do
	local deck = root:WaitForChild(deckName)
	local info = deck:WaitForChild("TrackInfo")
	local wave = info:WaitForChild("Waveform")
	addRule(deck, Vector2.yAxis, Vector2.zero)
	addRule(info, Vector2.yAxis, Vector2.zero)
	addRule(wave, Vector2.yAxis, Vector2.zero)
	addRule(info:WaitForChild("Timestamp"), Vector2.zero, Vector2.yAxis)
	local infoBottom = info.Position.Y.Offset + info.Size.Y.Offset
	for _, child in deck:GetChildren() do
		if child:IsA("GuiObject") and child ~= info and child.Position.Y.Offset >= infoBottom then
			addRule(child, Vector2.zero, Vector2.yAxis)
		end
	end
end

local wantedSize = MIN_SIZE
local size = MIN_SIZE
local scale = 1
local wantedPos = Vector2.zero
local windowPos = Vector2.zero
local hidden = false
local userPlaced = false
local peekShown = false
local moveStart: { input: Vector2, window: Vector2 }? = nil
local resizeStart: { input: Vector2, size: Vector2, axes: Vector2 }? = nil
local slide: Tween? = nil

local function screenSize(): Vector2
	return gui.AbsoluteSize
end

local function fitScale(): number
	local screen = screenSize()
	return math.min(1, (screen.X - SCREEN_MARGIN) / MIN_SIZE.X, (screen.Y - SCREEN_MARGIN) / MIN_SIZE.Y)
end

local function clampSize(wanted: Vector2): Vector2
	local screen = screenSize()
	local maxWidth = math.max(MIN_SIZE.X, math.min(WindowConfig.MaxWidth, screen.X / scale))
	local maxHeight = math.max(MIN_SIZE.Y, math.min(WindowConfig.MaxHeight, screen.Y / scale))
	return Vector2.new(math.clamp(wanted.X, MIN_SIZE.X, maxWidth), math.clamp(wanted.Y, MIN_SIZE.Y, maxHeight))
end

local function clampPosition(position: Vector2): Vector2
	local screen = screenSize()
	local width = size.X * scale
	return Vector2.new(
		math.clamp(position.X, KEEP_ON_SCREEN_PX - width, math.max(0, screen.X - KEEP_ON_SCREEN_PX)),
		math.clamp(position.Y, 0, math.max(0, screen.Y - TITLE_BAR_HEIGHT * scale))
	)
end

local function shownPosition(): UDim2
	return UDim2.fromOffset(windowPos.X, windowPos.Y)
end

local function hiddenPosition(): UDim2
	return UDim2.fromOffset(windowPos.X, screenSize().Y + HIDDEN_DROP_PX)
end

local function layout()
	local extra = size - MIN_SIZE
	root.Size = UDim2.fromOffset(size.X, size.Y)
	for _, rule in rules do
		local grow = rule.grow * extra
		local move = rule.move * extra
		rule.instance.Size = rule.size + UDim2.fromOffset(grow.X, grow.Y)
		rule.instance.Position = rule.position + UDim2.fromOffset(move.X, move.Y)
	end
end

local function applyWindow()
	scale = fitScale()
	rootScale.Scale = scale
	size = clampSize(wantedSize)
	layout()
	windowPos = clampPosition(wantedPos)
	if not hidden and not slide then
		root.Position = shownPosition()
	end
end

local function placeDefault()
	scale = fitScale()
	wantedSize = MIN_SIZE
	size = clampSize(wantedSize)
	local screen = screenSize()
	local shown = size * scale
	wantedPos = Vector2.new((screen.X - shown.X) / 2, screen.Y - shown.Y - SCREEN_MARGIN)
	applyWindow()
end

local function stopSlide()
	if slide then
		slide:Cancel()
		slide = nil
	end
end

local function slideTo(object: GuiObject, position: UDim2): Tween
	local tween = TweenService:Create(object, SLIDE_TWEEN, { Position = position })
	tween:Play()
	return tween
end

local function hideWindow()
	if hidden then
		return
	end
	hidden = true
	moveStart = nil
	resizeStart = nil
	stopSlide()
	slide = slideTo(root, hiddenPosition())
end

local function showWindow()
	if not hidden then
		return
	end
	hidden = false
	stopSlide()
	local tween = slideTo(root, shownPosition())
	slide = tween
	tween.Completed:Connect(function()
		if slide == tween then
			slide = nil
		end
	end)
	slideTo(peekTab, PEEK_HIDDEN_POS)
	peekShown = false
end

moveDetector.DragStart:Connect(function(inputPosition: Vector2)
	if hidden then
		return
	end
	stopSlide()
	userPlaced = true
	moveStart = { input = inputPosition, window = windowPos }
end)

moveDetector.DragContinue:Connect(function(inputPosition: Vector2)
	local start = moveStart
	if not start then
		return
	end
	wantedPos = clampPosition(start.window + (inputPosition - start.input))
	windowPos = wantedPos
	root.Position = shownPosition()
end)

moveDetector.DragEnd:Connect(function()
	moveStart = nil
end)

local function bindResizeHandle(handle: GuiObject, axes: Vector2)
	local detector = handle:WaitForChild("ResizeDetector")
	local hovered = false
	local function refresh()
		if not handle:IsA("Frame") then
			return
		end
		local active = resizeStart ~= nil and resizeStart.axes == axes
		handle.BackgroundTransparency = if hovered or active then HANDLE_HOVER_TRANSPARENCY else 1
	end
	if handle:IsA("Frame") then
		handle.MouseEnter:Connect(function()
			hovered = true
			refresh()
		end)
		handle.MouseLeave:Connect(function()
			hovered = false
			refresh()
		end)
	end
	detector.DragStart:Connect(function(inputPosition: Vector2)
		if hidden then
			return
		end
		stopSlide()
		userPlaced = true
		resizeStart = { input = inputPosition, size = size, axes = axes }
		refresh()
	end)
	detector.DragContinue:Connect(function(inputPosition: Vector2)
		local start = resizeStart
		if not start or start.axes ~= axes then
			return
		end
		local delta = (inputPosition - start.input) / scale
		wantedSize = clampSize(start.size + delta * axes)
		size = wantedSize
		layout()
		windowPos = clampPosition(wantedPos)
		root.Position = shownPosition()
	end)
	detector.DragEnd:Connect(function()
		resizeStart = nil
		refresh()
	end)
end

bindResizeHandle(root:WaitForChild("RightEdge"), Vector2.xAxis)
bindResizeHandle(root:WaitForChild("BottomEdge"), Vector2.yAxis)
bindResizeHandle(root:WaitForChild("ResizeGrip"), Vector2.one)

hideButton.MouseButton1Click:Connect(hideWindow)
peekTab.MouseButton1Click:Connect(showWindow)

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if not userPlaced then
		placeDefault()
	end
	if hidden then
		windowPos = clampPosition(wantedPos)
		root.Position = hiddenPosition()
	else
		applyWindow()
	end
end)

RunService.RenderStepped:Connect(function()
	if not gui.Enabled then
		return
	end
	local wantPeek = false
	if hidden then
		if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
			wantPeek = true
		else
			local mouseY = UserInputService:GetMouseLocation().Y
			wantPeek = (screenSize().Y + gui.AbsolutePosition.Y - mouseY) <= BOTTOM_REVEAL_PX
		end
	end
	if wantPeek ~= peekShown then
		peekShown = wantPeek
		slideTo(peekTab, if wantPeek then PEEK_SHOWN_POS else PEEK_HIDDEN_POS)
	end
end)

if screenSize().X <= 0 then
	gui:GetPropertyChangedSignal("AbsoluteSize"):Wait()
end
placeDefault()

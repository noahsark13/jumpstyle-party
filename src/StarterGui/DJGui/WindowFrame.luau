local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local BoothTheme = require(script.Parent:WaitForChild("BoothTheme"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).Window

local KEEP_ON_SCREEN_PX = 80
local HIDDEN_DROP_PX = 40
local HANDLE_HOVER_TRANSPARENCY = 0.6
local SLIDE = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

export type Rule = { instance: GuiObject, grow: Vector2, move: Vector2 }

local WindowFrame = {}
WindowFrame.__index = WindowFrame

function WindowFrame.new(frame: Frame, tab: TextButton, rules: { Rule })
	local gui = frame.Parent :: ScreenGui
	local titleBar = frame:WaitForChild("TitleBar")
	local minSize = Vector2.new(frame.Size.X.Offset, frame.Size.Y.Offset)
	local self = setmetatable({
		gui = gui,
		frame = frame,
		tab = tab,
		uiScale = frame:WaitForChild("UIScale") :: UIScale,
		titleHeight = titleBar.Size.Y.Offset,
		minSize = minSize,
		size = minSize,
		wantedSize = minSize,
		position = Vector2.zero,
		wantedPosition = Vector2.zero,
		scale = 1,
		inUse = false,
		shrunk = false,
		userPlaced = false,
		slide = nil :: Tween?,
		rules = {},
	}, WindowFrame)
	for _, rule in rules do
		table.insert(self.rules, {
			instance = rule.instance,
			grow = rule.grow,
			move = rule.move,
			position = rule.instance.Position,
			size = rule.instance.Size,
		})
	end
	BoothTheme.accent(tab:WaitForChild("Line"), "BackgroundColor3")
	self:bindMove(titleBar:WaitForChild("MoveDetector"))
	self:bindResize(frame:WaitForChild("RightEdge"), Vector2.xAxis)
	self:bindResize(frame:WaitForChild("BottomEdge"), Vector2.yAxis)
	self:bindResize(frame:WaitForChild("ResizeGrip"), Vector2.one)
	titleBar:WaitForChild("ShrinkBtn").Activated:Connect(function()
		self:shrink()
	end)
	tab.Activated:Connect(function()
		self:restore()
	end)
	return self
end

function WindowFrame.fitScale(self): number
	local screen = Headset.room(self.gui)
	local reserved = Config.Margin + Config.ButtonSpace
	if screen.Y < Config.CompactBelowHeight then
		reserved = Config.Margin + Config.TabSpace
	elseif screen.X < Config.SideBySideWidth then
		reserved = Config.LeaveSpace + Config.ButtonSpace
	end
	return math.min(1, (screen.X - Config.Margin * 2) / self.minSize.X, (screen.Y - reserved) / self.minSize.Y)
end

function WindowFrame.shownSize(self): Vector2
	return self.size * self.scale
end

function WindowFrame.clampSize(self, wanted: Vector2): Vector2
	local screen = Headset.room(self.gui)
	local least = self.minSize
	return Vector2.new(
		math.clamp(wanted.X, least.X, math.max(least.X, math.min(Config.MaxWidth, screen.X / self.scale))),
		math.clamp(wanted.Y, least.Y, math.max(least.Y, math.min(Config.MaxHeight, screen.Y / self.scale)))
	)
end

function WindowFrame.clampPosition(self, position: Vector2): Vector2
	local screen = Headset.room(self.gui)
	return Vector2.new(
		math.clamp(position.X, KEEP_ON_SCREEN_PX - self:shownSize().X, math.max(0, screen.X - KEEP_ON_SCREEN_PX)),
		math.clamp(position.Y, 0, math.max(0, screen.Y - self.titleHeight * self.scale))
	)
end

function WindowFrame.stopSlide(self)
	if self.slide then
		self.slide:Cancel()
		self.slide = nil
	end
end

function WindowFrame.slideTo(self, position: UDim2, done: (() -> ())?)
	self:stopSlide()
	local tween = TweenService:Create(self.frame, SLIDE, { Position = position })
	self.slide = tween
	tween.Completed:Connect(function(state)
		if self.slide == tween and state == Enum.PlaybackState.Completed then
			self.slide = nil
			if done then
				done()
			end
		end
	end)
	tween:Play()
end

function WindowFrame.shownPosition(self): UDim2
	return UDim2.fromOffset(self.position.X, self.position.Y)
end

function WindowFrame.layout(self)
	local extra = self.size - self.minSize
	self.frame.Size = UDim2.fromOffset(self.size.X, self.size.Y)
	for _, rule in self.rules do
		local grow = rule.grow * extra
		local move = rule.move * extra
		rule.instance.Size = rule.size + UDim2.fromOffset(grow.X, grow.Y)
		rule.instance.Position = rule.position + UDim2.fromOffset(move.X, move.Y)
	end
end

function WindowFrame.refit(self)
	self.scale = self:fitScale()
	self.uiScale.Scale = self.scale
	self.size = self:clampSize(self.wantedSize)
	self:layout()
	self.position = self:clampPosition(self.wantedPosition)
	if not self.shrunk and not self.slide then
		self.frame.Position = self:shownPosition()
	end
end

function WindowFrame.place(self, position: Vector2)
	self.wantedPosition = position
	self:refit()
end

function WindowFrame.setLeast(self, least: Vector2)
	if least == self.minSize then
		return
	end
	self.wantedSize += least - self.minSize
	self.minSize = least
	self:refit()
end

function WindowFrame.setInUse(self, inUse: boolean)
	self:stopSlide()
	self.inUse = inUse
	self.shrunk = false
	self.frame.Visible = inUse
	self.tab.Visible = false
	self:refit()
end

function WindowFrame.shrink(self, instant: boolean?)
	if not self.inUse or self.shrunk then
		return
	end
	self.shrunk = true
	self.tab.Visible = true
	if instant then
		self:stopSlide()
		self.frame.Visible = false
		return
	end
	self:slideTo(UDim2.fromOffset(self.position.X, Headset.room(self.gui).Y + HIDDEN_DROP_PX), function()
		self.frame.Visible = false
	end)
end

function WindowFrame.restore(self)
	if not self.shrunk then
		return
	end
	self.shrunk = false
	self.tab.Visible = false
	if not self.frame.Visible then
		self.frame.Position = UDim2.fromOffset(self.position.X, Headset.room(self.gui).Y + HIDDEN_DROP_PX)
		self.frame.Visible = true
	end
	self:slideTo(self:shownPosition())
end

function WindowFrame.covers(self, point: Vector3): boolean
	if not self.inUse or self.shrunk then
		return false
	end
	local corner, size = self.frame.AbsolutePosition, self.frame.AbsoluteSize
	return point.X >= corner.X and point.Y >= corner.Y and point.X <= corner.X + size.X and point.Y <= corner.Y + size.Y
end

function WindowFrame.bindMove(self, detector: UIDragDetector)
	local start: { input: Vector2, position: Vector2 }? = nil
	detector.DragStart:Connect(function(input: Vector2)
		if self.shrunk then
			return
		end
		self:stopSlide()
		self.userPlaced = true
		start = { input = input, position = self.position }
	end)
	detector.DragContinue:Connect(function(input: Vector2)
		if not start or self.shrunk then
			return
		end
		self.position = self:clampPosition(start.position + input - start.input)
		self.wantedPosition = self.position
		self.frame.Position = self:shownPosition()
	end)
	detector.DragEnd:Connect(function()
		start = nil
	end)
end

function WindowFrame.bindResize(self, handle: GuiObject, axes: Vector2)
	local detector = handle:WaitForChild("ResizeDetector") :: UIDragDetector
	local start: { input: Vector2, size: Vector2 }? = nil
	local hovered = false
	local function refresh()
		if handle:IsA("Frame") then
			handle.BackgroundTransparency = if hovered or start then HANDLE_HOVER_TRANSPARENCY else 1
		end
	end
	handle.MouseEnter:Connect(function()
		hovered = true
		refresh()
	end)
	handle.MouseLeave:Connect(function()
		hovered = false
		refresh()
	end)
	detector.DragStart:Connect(function(input: Vector2)
		if self.shrunk then
			return
		end
		self:stopSlide()
		self.userPlaced = true
		start = { input = input, size = self.size }
		refresh()
	end)
	detector.DragContinue:Connect(function(input: Vector2)
		if not start or self.shrunk then
			return
		end
		self.wantedSize = self:clampSize(start.size + (input - start.input) / self.scale * axes)
		self:refit()
	end)
	detector.DragEnd:Connect(function()
		start = nil
		refresh()
	end)
end

return WindowFrame

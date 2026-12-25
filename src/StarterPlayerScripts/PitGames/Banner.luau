local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local B = require(ReplicatedStorage.Config.PitGames).Hud.Banner

local OUT = Enum.EasingDirection.Out
local IN = Enum.EasingDirection.In

export type Call = {
	title: string,
	sub: string?,
	tone: string,
	hold: number?,
	delay: number?,
	quick: boolean?,
}

local Banner = {}
Banner.__index = Banner

local random = Random.new()

function Banner.new(gui: ScreenGui)
	local frame = gui:WaitForChild("Banner")
	local sub = frame:WaitForChild("Sub")
	local templates = gui:WaitForChild("Templates")
	return setmetatable({
		gui = gui,
		frame = frame,
		scale = frame:WaitForChild("UIScale"),
		row = frame:WaitForChild("Row"),
		sub = sub,
		subStroke = sub:WaitForChild("UIStroke"),
		subHome = sub.Position,
		letterTemplate = templates:WaitForChild("Letter"),
		gapTemplate = templates:WaitForChild("Gap"),
		letters = {},
		queue = {},
		current = nil,
		clearance = 0,
		height = 0,
		epoch = {},
		connection = nil,
	}, Banner)
end

function Banner:wipe()
	for _, child in self.row:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	table.clear(self.letters)
	self.current = nil
	self.frame.Visible = false
end

function Banner:clear()
	self.epoch = {}
	table.clear(self.queue)
	self:wipe()
	if self.connection then
		self.connection:Disconnect()
		self.connection = nil
	end
end

function Banner:build(call: Call)
	self:wipe()
	local tone = B.Tones[call.tone]
	local order = 0
	for first, last in utf8.graphemes(call.title) do
		local text = string.sub(call.title, first, last)
		order += 1
		local slot
		if text == " " then
			slot = self.gapTemplate:Clone()
		else
			slot = self.letterTemplate:Clone()
			slot.Text = text
			local pop = slot.Pop
			pop.Shade.Text = text
			pop.Face.Text = text
			pop.Face.UIGradient.Color = ColorSequence.new(tone.Top, tone.Bottom)
			pop.UIScale.Scale = 0
			table.insert(self.letters, {
				pop = pop,
				scale = pop.UIScale,
				home = pop.Position,
				tilt = random:NextNumber(-B.Tilt, B.Tilt),
			})
		end
		slot.LayoutOrder = order
		slot.Visible = true
		slot.Parent = self.row
	end
	self.sub.Text = call.sub or ""
	self.sub.TextTransparency = 1
	self.subStroke.Transparency = 1
	self.frame.Visible = true
	self.current = {
		call = call,
		tone = tone,
		stagger = math.min(B.Stagger, B.Spread / math.max(#self.letters, 1)),
		startAt = nil,
		leaveAt = nil,
	}
end

function Banner:fit()
	for _, letter in self.letters do
		local slot = letter.pop.Parent
		local wide = slot.AbsoluteSize.X / self.scale.Scale
		slot.AutomaticSize = Enum.AutomaticSize.None
		slot.Size = UDim2.new(0, wide, slot.Size.Y.Scale, slot.Size.Y.Offset)
	end
	local room = self.gui.AbsoluteSize
	local width = self.row.AbsoluteSize.X / self.scale.Scale
	local scale = math.min(
		math.clamp(room.Y / B.FullHeight, B.MinScale, B.MaxScale),
		(room.X - B.Margin * 2) / math.max(width, 1)
	)
	self.scale.Scale = scale
	local half = self.frame.Size.Y.Offset / 2 * scale
	self.frame.Position = UDim2.new(0.5, 0, 0, math.max(room.Y * self.height, self.clearance + half))
end

function Banner:draw(now: number)
	local current = self.current
	local tone = current.tone
	local still = GuiService.ReducedMotionEnabled
	local since = now - current.startAt
	local gone = if current.leaveAt then now - current.leaveAt else nil
	local settled = B.EnterSeconds + current.stagger * #self.letters
	for index, letter in self.letters do
		local into = math.clamp((since - (index - 1) * current.stagger) / B.EnterSeconds, 0, 1)
		local away = if gone
			then math.clamp((gone - (index - 1) * current.stagger * B.LeaveShare) / B.LeaveSeconds, 0, 1)
			else 0
		local size, drop, turn = 1, 0, 0
		if still then
			size = if away > 0 then 0 else 1
		else
			local eased = TweenService:GetValue(into, Enum.EasingStyle.Back, OUT)
			if tone.Slam then
				local fall = TweenService:GetValue(into, Enum.EasingStyle.Quad, IN)
				size = if into > 0 then B.SlamScale + (1 - B.SlamScale) * fall else 0
				local after = since - settled
				if after > 0 and after < B.ShakeSeconds then
					local left = 1 - after / B.ShakeSeconds
					drop = math.sin(after * B.ShakeSpeed + index * 2) * B.Shake * left
					turn = math.cos(after * B.ShakeSpeed + index) * B.Shake * 0.5 * left
				end
			else
				size = eased
				drop = (1 - eased) * B.Rise
				turn = (1 - eased) * letter.tilt
			end
			if tone.Wave then
				drop -= math.max(math.sin(since * B.WaveSpeed - index * B.WaveStep), 0) * B.Wave * into
			end
			size *= 1 - TweenService:GetValue(away, Enum.EasingStyle.Back, IN)
		end
		letter.scale.Scale = math.max(size, 0)
		letter.pop.Position = letter.home + UDim2.fromOffset(0, drop)
		letter.pop.Rotation = turn
	end
	local shown = math.clamp((since - B.SubDelay) / B.SubSeconds, 0, 1)
	if gone then
		shown *= 1 - math.clamp(gone / B.LeaveSeconds, 0, 1)
	end
	local soft = TweenService:GetValue(shown, Enum.EasingStyle.Quad, OUT)
	self.sub.TextTransparency = 1 - soft
	self.subStroke.Transparency = 1 - soft
	self.sub.Position = self.subHome + UDim2.fromOffset(0, if still then 0 else (1 - soft) * B.SubRise)
end

function Banner:step()
	local now = os.clock()
	local current = self.current
	if not current then
		local following = table.remove(self.queue, 1)
		if following then
			self:build(following)
		else
			self:clear()
		end
		return
	end
	if not current.startAt then
		self:fit()
		current.startAt = now
	end
	local since = now - current.startAt
	local hold = current.call.hold or B.HoldSeconds
	if #self.queue > 0 then
		hold =
			math.min(hold, if self.queue[1].quick then 0 elseif current.call.sub then B.ReadSeconds else B.RushSeconds)
	end
	if not current.leaveAt and since >= hold then
		current.leaveAt = now
	end
	if current.leaveAt and now - current.leaveAt >= B.LeaveSeconds + B.Spread * B.LeaveShare then
		self:wipe()
		return
	end
	self:draw(now)
end

function Banner:push(call: Call)
	if call.quick then
		table.clear(self.queue)
	end
	table.insert(self.queue, call)
	if not self.connection then
		self.connection = RunService.RenderStepped:Connect(function()
			self:step()
		end)
	end
end

function Banner:say(call: Call)
	if not call.delay then
		self:push(call)
		return
	end
	local epoch = self.epoch
	task.delay(call.delay, function()
		if self.epoch == epoch then
			self:push(call)
		end
	end)
end

return Banner

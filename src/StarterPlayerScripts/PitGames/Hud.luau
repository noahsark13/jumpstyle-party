local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local H = require(ReplicatedStorage.Config.PitGames).Hud

local HEAT_EDGE = 0.002

local Hud = {}
Hud.__index = Hud

function Hud.new(gui: ScreenGui, send: (string, any?) -> ())
	local board = gui:WaitForChild("Board")
	local cards = board:WaitForChild("Cards")
	local centre = cards:WaitForChild("Centre")
	local strip = board:WaitForChild("Strip")
	local note = strip:WaitForChild("Note")
	local templates = gui:WaitForChild("Templates")
	local power = gui:WaitForChild("Power")
	local reticle = gui:WaitForChild("Reticle")
	local ring = reticle:WaitForChild("Ring")
	local callout = gui:WaitForChild("Callout")
	local timer = centre:WaitForChild("Timer")
	local self = setmetatable({
		gui = gui,
		board = board,
		scale = board:WaitForChild("UIScale"),
		cards = cards,
		centre = centre,
		title = centre:WaitForChild("Title"),
		clock = centre:WaitForChild("Clock"),
		state = centre:WaitForChild("State"),
		timer = timer,
		fill = timer:WaitForChild("Fill"),
		status = note:WaitForChild("Status"),
		detail = note:WaitForChild("Detail"),
		note = note,
		strip = strip,
		mode = strip:WaitForChild("Mode"),
		start = strip:WaitForChild("Start"),
		rerack = strip:WaitForChild("Rerack"),
		leave = strip:WaitForChild("Leave"),
		cardTemplate = templates:WaitForChild("Card"),
		avatarTemplate = templates:WaitForChild("Avatar"),
		pipTemplate = templates:WaitForChild("Pip"),
		slotTemplate = templates:WaitForChild("Slot"),
		shown = {},
		slots = {},
		power = power,
		powerFill = power:WaitForChild("Fill"),
		heat = power:WaitForChild("Heat"),
		heatGradient = power.Heat:WaitForChild("Gradient"),
		hint = gui:WaitForChild("Hint"),
		reticle = reticle,
		ring = ring,
		ringStroke = ring:WaitForChild("UIStroke"),
		callout = callout,
		calloutScale = callout:WaitForChild("UIScale"),
		calloutToken = nil,
		view = nil,
	}, Hud)
	for button, kind in
		{ [self.start] = "Start", [self.leave] = "Leave", [self.mode] = "Mode", [self.rerack] = "Rerack" }
	do
		button.Activated:Connect(function()
			send(kind)
		end)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:fit()
	end)
	self.reticle.Visible = false
	self.callout.Visible = false
	self:show(nil)
	return self
end

local function setText(label: TextLabel, text: string?)
	label.Text = text or ""
	label.Visible = label.Text ~= ""
end

local function fillAvatars(holder: Frame, template: ImageLabel, ids: { number })
	local key = table.concat(ids, ",")
	if holder:GetAttribute("Ids") == key then
		return
	end
	holder:SetAttribute("Ids", key)
	for _, child in holder:GetChildren() do
		if child:IsA("ImageLabel") then
			child:Destroy()
		end
	end
	for index, id in ids do
		local avatar = template:Clone()
		avatar.Image = `rbxthumb://type=AvatarHeadShot&id={id}&w=150&h=150`
		avatar.LayoutOrder = index
		avatar.Visible = true
		avatar.Parent = holder
	end
end

local function fillPips(holder: Frame, template: Frame, pips: { number }?, colour: Color3)
	holder.Visible = pips ~= nil
	if not pips then
		return
	end
	for _, pip in holder:GetChildren() do
		if pip:IsA("Frame") then
			pip.Visible = pip.LayoutOrder <= pips[2]
		end
	end
	for index = 1, pips[2] do
		local pip = holder:FindFirstChild(tostring(index))
		if not pip then
			pip = template:Clone()
			pip.Name = tostring(index)
			pip.LayoutOrder = index
			pip.Visible = true
			pip.Parent = holder
		end
		pip.BackgroundColor3 = if index <= pips[1] then colour else H.Colours.PipOff
	end
end

function Hud:drawCard(index: number, info, playing: boolean)
	local card = self.shown[index]
	if not card then
		card = self.cardTemplate:Clone()
		card.LayoutOrder = index * 2
		card.Visible = true
		card.Parent = self.cards
		self.shown[index] = card
	end
	local colour = H.Colours[info.colour or "Accent"]
	local infoFrame = card.Info
	infoFrame:FindFirstChild("Name").Text = info.name
	setText(infoFrame.Sub, info.sub)
	fillAvatars(card.Avatars, self.avatarTemplate, info.ids)
	fillPips(infoFrame.Pips, self.pipTemplate, info.pips, colour)
	local waiting = playing and not info.active
	card.Turn.Enabled = info.active == true
	card.Turn.Color = colour
	infoFrame:FindFirstChild("Name").TextTransparency = if waiting then H.IdleFade else 0
	card.Score.TextTransparency = if waiting then H.IdleFade else 0
	for _, avatar in card.Avatars:GetChildren() do
		if avatar:IsA("ImageLabel") then
			avatar.ImageTransparency = if waiting then H.IdleFade else 0
		end
	end
	local score = info.score or ""
	if card.Score.Text ~= score then
		if card.Score.Text ~= "" and score ~= "" then
			local pop = card.Score.UIScale
			pop.Scale = H.ScorePop
			TweenService:Create(pop, TweenInfo.new(H.ScorePopSeconds), { Scale = 1 }):Play()
		end
		card.Score.Text = score
	end
	card.Score.Visible = score ~= ""
end

function Hud:fit()
	local gap = self.cards.UIListLayout.Padding.Offset
	local width = self.centre.Size.X.Offset
		+ #self.shown * (self.cardTemplate.Size.X.Offset + gap)
		+ #self.slots * (self.slotTemplate.Size.X.Offset + gap)
	local room = self.gui.AbsoluteSize
	local wide = (room.X - H.SideMargin * 2) / width
	self.scale.Scale = math.min(wide, math.clamp(room.Y / H.FullHeight, H.MinScale, 1))
end

function Hud:bottom(): number
	local tall = self.cards.Size.Y.Offset + self.board.UIListLayout.Padding.Offset + self.strip.Size.Y.Offset
	return GuiService:GetGuiInset().Y + self.board.Position.Y.Offset + tall * self.scale.Scale + H.BelowGap
end

function Hud:show(view)
	self.view = view
	self.board.Visible = view ~= nil
	local infos = if view and view.cards then view.cards else {}
	local open = if view and view.open then view.open else 0
	for index = #self.shown, #infos + 1, -1 do
		table.remove(self.shown, index):Destroy()
	end
	for index = #self.slots, open + 1, -1 do
		table.remove(self.slots, index):Destroy()
	end
	if not view then
		self.hint.Visible = false
		self.power.Visible = false
		return
	end
	local playing = view.phase ~= "Lobby" and view.phase ~= "Result"
	for index, info in infos do
		self:drawCard(index, info, playing)
	end
	for index = 1, open do
		local slot = self.slots[index]
		if not slot then
			slot = self.slotTemplate:Clone()
			slot.Visible = true
			slot.Parent = self.cards
			self.slots[index] = slot
		end
		slot.LayoutOrder = (#infos + index) * 2
	end
	self.centre.LayoutOrder = math.floor((#infos + open) / 2) * 2 + 1
	self:fit()
	self.title.Text = view.title or ""
	self.state.Text = if view.active
		then "Your turn"
		elseif view.phase == "Result" then "Game over"
		elseif view.phase == "Lobby" then (if view.endsAt then "Starts in" else "Players")
		else view.sub or "Their turn"
	self.state.TextColor3 = if view.active then H.Colours.Turn else self.title.TextColor3
	setText(self.status, view.status)
	setText(self.detail, view.detail)
	self.note.Visible = self.status.Visible or self.detail.Visible
	setText(self.hint, view.hint)
	self.start.Visible = view.canStart == true
	self.mode.Visible = view.canMode == true
	self.mode.Text = view.modeText or ""
	self.rerack.Visible = view.rerack ~= nil
	self.rerack.Text = view.rerack or ""
	self.leave.Visible = view.phase ~= "Result"
	self:tick()
end

function Hud:setPower(value: number?, heat: boolean?)
	self.power.Visible = value ~= nil
	self.powerFill.Visible = not heat
	self.heat.Visible = heat == true
	if not value then
		return
	end
	if heat then
		local edge = math.clamp(value, HEAT_EDGE, 1 - HEAT_EDGE * 2)
		self.heatGradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(edge, 0),
			NumberSequenceKeypoint.new(edge + HEAT_EDGE, if value >= 1 - HEAT_EDGE * 2 then 0 else 1),
			NumberSequenceKeypoint.new(1, if value >= 1 - HEAT_EDGE * 2 then 0 else 1),
		})
	else
		self.powerFill.Size = UDim2.fromScale(value, 1)
	end
end

function Hud:tick()
	local view = self.view
	if not view then
		return
	end
	local timed = view.endsAt ~= nil and view.length ~= nil and view.phase ~= "Result"
	self.timer.Visible = timed
	if not timed then
		self.clock.Text = view.count or "–"
		self.clock.TextColor3 = self.status.TextColor3
		return
	end
	local left = math.max(view.endsAt - Workspace:GetServerTimeNow(), 0)
	local seconds = math.ceil(left)
	local low = view.active and seconds <= H.LowSeconds
	self.clock.Text = string.format("%d:%02d", seconds // 60, seconds % 60)
	self.clock.TextColor3 = if low then H.Colours.Low else self.status.TextColor3
	self.fill.BackgroundColor3 = if low then H.Colours.Low else H.Colours.Accent
	self.fill.Size = UDim2.fromScale(math.clamp(left / view.length, 0, 1), 1)
end

function Hud:setHint(text: string?)
	setText(self.hint, text)
end

function Hud:setReticle(position: Vector2?, radius: number?, steady: boolean?)
	self.reticle.Visible = position ~= nil
	if position and radius then
		self.reticle.Position = UDim2.fromOffset(position.X, position.Y)
		local size = math.max(radius * 2, 10)
		self.ring.Size = UDim2.fromOffset(size, size)
		self.ringStroke.Color = if steady then Color3.fromRGB(140, 255, 170) else Color3.fromRGB(255, 255, 255)
	end
end

function Hud:flash(text: string, seconds: number, big: boolean)
	local token = {}
	self.calloutToken = token
	self.callout.Text = text
	self.callout.TextSize = if big then 46 else 30
	self.callout.Visible = true
	self.calloutScale.Scale = 0.6
	TweenService
		:Create(self.calloutScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	task.delay(seconds, function()
		if self.calloutToken == token then
			self.callout.Visible = false
		end
	end)
end

return Hud

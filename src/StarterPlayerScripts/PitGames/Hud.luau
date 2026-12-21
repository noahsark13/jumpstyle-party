local Workspace = game:GetService("Workspace")

local Hud = {}
Hud.__index = Hud

function Hud.new(gui: ScreenGui, send: (string, any?) -> ())
	local panel = gui:WaitForChild("Panel")
	local buttons = panel:WaitForChild("Buttons")
	local power = gui:WaitForChild("Power")
	local self = setmetatable({
		gui = gui,
		panel = panel,
		title = panel:WaitForChild("Title"),
		lines = panel:WaitForChild("Lines"),
		status = panel:WaitForChild("Status"),
		detail = panel:WaitForChild("Detail"),
		timer = panel:WaitForChild("Timer"),
		start = buttons:WaitForChild("Start"),
		leave = buttons:WaitForChild("Leave"),
		power = power,
		powerFill = power:WaitForChild("Fill"),
		sweet = power:WaitForChild("Sweet"),
		hint = gui:WaitForChild("Hint"),
		view = nil,
	}, Hud)
	self.fill = self.timer:WaitForChild("Fill")
	self.start.Activated:Connect(function()
		send("Start")
	end)
	self.leave.Activated:Connect(function()
		send("Leave")
	end)
	self:show(nil)
	return self
end

local function setText(label: TextLabel, text: string?)
	label.Text = text or ""
	label.Visible = label.Text ~= ""
end

function Hud:show(view)
	self.view = view
	self.panel.Visible = view ~= nil
	if not view then
		self.hint.Visible = false
		self.power.Visible = false
		return
	end
	self.title.Text = view.title or ""
	setText(self.lines, if view.lines then table.concat(view.lines, "\n") else nil)
	setText(self.status, view.status)
	setText(self.detail, view.detail)
	setText(self.hint, view.hint)
	self.start.Visible = view.canStart == true
	self.timer.Visible = view.endsAt ~= nil
end

function Hud:setPower(value: number?, sweet: number?, width: number?)
	self.power.Visible = value ~= nil
	if value then
		self.powerFill.Size = UDim2.fromScale(value, 1)
	end
	self.sweet.Visible = sweet ~= nil
	if sweet and width then
		self.sweet.Position = UDim2.fromScale(sweet - width, 0)
		self.sweet.Size = UDim2.fromScale(width * 2, 1)
	end
end

function Hud:tick()
	local view = self.view
	if view and view.endsAt and view.length then
		local left = math.clamp((view.endsAt - Workspace:GetServerTimeNow()) / view.length, 0, 1)
		self.fill.Size = UDim2.fromScale(left, 1)
	end
end

return Hud

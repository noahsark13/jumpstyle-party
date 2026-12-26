--!strict
local TextService = game:GetService("TextService")

local FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.SemiBold)
local TEXT = Color3.fromRGB(245, 245, 247)
local SOFT = Color3.fromRGB(150, 147, 168)
local CARD = Color3.fromRGB(20, 18, 27)
local PICKED = Color3.fromRGB(46, 41, 66)
local VIOLET = Color3.fromRGB(132, 92, 255)
local PINK = Color3.fromRGB(255, 86, 178)
local GOOD = Color3.fromRGB(132, 230, 166)
local BAD = Color3.fromRGB(255, 140, 140)
local WIDTH = 600
local ROW_HEIGHT = 32
local ROWS = 7
local LABEL_SIZE = 15
local NOTE_GAP = 12

export type Row = { button: TextButton, label: TextLabel, note: TextLabel }

local function make(class: string, properties: { [string]: any }, parent: Instance?): any
	local instance = Instance.new(class) :: any
	for name, value in properties do
		instance[name] = value
	end
	instance.Parent = parent
	return instance
end

local function text(class: string, size: number, color: Color3, parent: Instance, extra: { [string]: any }): any
	local label = make(class, {
		BackgroundTransparency = 1,
		FontFace = FONT,
		TextSize = size,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, nil)
	for name, value in extra do
		label[name] = value
	end
	label.Parent = parent
	return label
end

local function gradient(parent: Instance)
	make("UIGradient", { Color = ColorSequence.new(VIOLET, PINK) }, parent)
end

local gui = make("ScreenGui", {
	Name = "AdminBar",
	ResetOnSpawn = false,
	DisplayOrder = 50,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, nil)
local panel = make("Frame", {
	Name = "Panel",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.16),
	Size = UDim2.fromScale(0.92, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = CARD,
	BackgroundTransparency = 0.04,
	Visible = false,
}, gui)
make("UISizeConstraint", { MaxSize = Vector2.new(WIDTH, math.huge) }, panel)
make("UICorner", { CornerRadius = UDim.new(0, 14) }, panel)
gradient(make("UIStroke", { Thickness = 1.5, Color = Color3.new(1, 1, 1), Transparency = 0.25 }, panel))
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, panel)

local top = make("Frame", { Name = "Top", Size = UDim2.new(1, 0, 0, 52), BackgroundTransparency = 1 }, panel)
local mark = text("TextLabel", 26, Color3.new(1, 1, 1), top, {
	Text = ";",
	Position = UDim2.fromOffset(18, -3),
	Size = UDim2.new(0, 16, 1, 0),
})
gradient(mark)
local box = text("TextBox", 19, TEXT, top, {
	Name = "Box",
	Text = "",
	PlaceholderText = "Type a command",
	PlaceholderColor3 = SOFT,
	ClearTextOnFocus = false,
	ClipsDescendants = true,
	Position = UDim2.fromOffset(42, 0),
	Size = UDim2.new(1, -60, 1, 0),
})

local list = make("Frame", {
	Name = "List",
	LayoutOrder = 1,
	Size = UDim2.fromScale(1, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
}, panel)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, list)
make("UIPadding", {
	PaddingLeft = UDim.new(0, 8),
	PaddingRight = UDim.new(0, 8),
	PaddingBottom = UDim.new(0, 8),
}, list)

local rows: { Row } = {}
for index = 1, ROWS do
	local button = make("TextButton", {
		Name = `Row{index}`,
		LayoutOrder = index,
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
		BackgroundColor3 = PICKED,
		BackgroundTransparency = 1,
		Visible = false,
	}, list)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, button)
	local label = text("TextLabel", LABEL_SIZE, TEXT, button, {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.fromScale(0, 1),
	})
	local note = text("TextLabel", 13, SOFT, button, { TextTruncate = Enum.TextTruncate.AtEnd })
	table.insert(rows, { button = button, label = label, note = note })
end

local toast = text("TextLabel", 15, TEXT, gui, {
	Name = "Toast",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.16),
	AutomaticSize = Enum.AutomaticSize.XY,
	TextXAlignment = Enum.TextXAlignment.Center,
	BackgroundColor3 = CARD,
	BackgroundTransparency = 0.08,
	TextWrapped = true,
	Visible = false,
})
make("UISizeConstraint", { MaxSize = Vector2.new(760, math.huge) }, toast)
make("UICorner", { CornerRadius = UDim.new(0, 12) }, toast)
make("UIPadding", {
	PaddingTop = UDim.new(0, 10),
	PaddingBottom = UDim.new(0, 10),
	PaddingLeft = UDim.new(0, 18),
	PaddingRight = UDim.new(0, 18),
}, toast)

local BarView = { gui = gui, panel = panel, box = box, rows = rows }

local toastTurn = 0

function BarView.toast(message: string, ok: boolean?, seconds: number)
	toastTurn += 1
	local mine = toastTurn
	toast.Text = message
	toast.TextColor3 = if ok == nil then TEXT elseif ok then GOOD else BAD
	toast.Visible = message ~= ""
	task.delay(seconds, function()
		if toastTurn == mine then
			toast.Visible = false
		end
	end)
end

function BarView.hideToast()
	toastTurn += 1
	toast.Visible = false
end

function BarView.show(options: { { label: string, note: string } }, picked: number, problem: string?)
	local first = math.max(1, picked - ROWS + 1)
	for index, row in rows do
		local option = options[first + index - 1]
		local message = if index == 1 then problem else nil
		row.button.Visible = option ~= nil or message ~= nil
		row.button.BackgroundTransparency = if not message and option and first + index - 1 == picked then 0 else 1
		row.label.Text = message or (if option then option.label else "")
		row.label.TextColor3 = if message then BAD else TEXT
		row.note.Text = if option and not message then option.note else ""
		local params = Instance.new("GetTextBoundsParams")
		params.Text = row.label.Text
		params.Font = FONT
		params.Size = LABEL_SIZE
		params.Width = WIDTH
		local width = TextService:GetTextBoundsAsync(params).X
		row.note.Position = UDim2.fromOffset(12 + width + NOTE_GAP, 0)
		row.note.Size = UDim2.new(1, -(24 + width + NOTE_GAP), 1, 0)
		if message then
			for other = 2, ROWS do
				rows[other].button.Visible = false
			end
			return
		end
	end
end

function BarView.firstShown(picked: number): number
	return math.max(1, picked - ROWS + 1)
end

return BarView

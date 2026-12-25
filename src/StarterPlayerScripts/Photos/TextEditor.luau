local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local TextLayout = require(script.Parent.TextLayout)

local GHOST_FADE = 0.55
local LEAST_ARM = 12
local CARET = "|"
local HIDDEN_CARET = '<font transparency="1">|</font>'
local ESCAPES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;" }

type Drag = {
	kind: "Move" | "Shape",
	input: InputObject,
	from: Vector2,
	moved: boolean,
	x: number,
	y: number,
	size: number,
	tilt: number,
}

export type Host = {
	limits: any,
	layout: any,
	noteBox: TextBox,
	tools: GuiObject,
	ghost: string,
	pointAt: (at: Vector2) -> Vector2?,
	placeBeside: ((tools: GuiObject) -> ())?,
	onFull: () -> (),
}

local handleTemplate = ReplicatedStorage:WaitForChild("PhotoProps"):WaitForChild("BackHandle")
local TextEditor = {}

function TextEditor.new(host: Host)
	local Back = host.limits
	local Layout = host.layout
	local noteBox = host.noteBox
	local tools = host.tools
	local inks = tools:WaitForChild("Inks")
	local swatch = inks:WaitForChild("Swatch")

	local Editor = {}

	local back: GuiObject? = nil
	local handle: GuiObject? = nil
	local boxes: { TextLayout.Box } = {}
	local labels: { [TextLayout.Box]: TextLabel } = {}
	local swatches: { [number]: GuiButton } = {}
	local selected: TextLayout.Box? = nil
	local drag: Drag? = nil
	local lastInk = 1
	local fresh = false
	local caretOn = true
	local caretFrom = 0

	local function pointOf(input: InputObject): Vector2?
		local at = host.pointAt(Vector2.new(input.Position.X, input.Position.Y))
		return at and back and at * back.AbsoluteSize
	end

	local function centreOf(label: GuiObject): Vector2
		return label.AbsolutePosition + label.AbsoluteSize / 2 - back.AbsolutePosition
	end

	local function turned(vector: Vector2, degrees: number): Vector2
		local cos, sin = math.cos(math.rad(degrees)), math.sin(math.rad(degrees))
		return Vector2.new(vector.X * cos - vector.Y * sin, vector.X * sin + vector.Y * cos)
	end

	local function isBlank(box: TextLayout.Box): boolean
		return not string.find(box.text, "%S")
	end

	local function escape(text: string): string
		return (string.gsub(text, "[&<>]", ESCAPES))
	end

	local function withCaret(box: TextLayout.Box): string
		local caret = if caretOn then CARET else HIDDEN_CARET
		if box.text == "" then
			return caret .. escape(host.ghost)
		end
		local at = math.clamp(noteBox.CursorPosition, 1, #box.text + 1)
		return escape(string.sub(box.text, 1, at - 1)) .. caret .. escape(string.sub(box.text, at))
	end

	local function redraw(box: TextLayout.Box)
		local label = labels[box]
		if back and label then
			local empty = box.text == ""
			local typing = box == selected and noteBox:IsFocused()
			label.RichText = typing
			Layout.place(back, label, box, if typing then withCaret(box) elseif empty then host.ghost else box.text)
			label.TextTransparency = if empty then GHOST_FADE else 0
		end
	end

	local function discard(box: TextLayout.Box)
		local index = table.find(boxes, box)
		if index then
			table.remove(boxes, index)
		end
		labels[box]:Destroy()
		labels[box] = nil
	end

	local function choose(box: TextLayout.Box?)
		local before = selected
		selected = box
		noteBox.Text = if box then box.text else ""
		for other, label in labels do
			label.Outline.Enabled = other == box
		end
		if before and before ~= box and labels[before] and isBlank(before) then
			discard(before)
		end
	end

	local function remove(box: TextLayout.Box)
		if selected == box then
			drag = nil
			choose(nil)
		end
		if labels[box] then
			discard(box)
		end
	end

	local function put(box: TextLayout.Box)
		table.insert(boxes, box)
		labels[box] = Layout.add(back, box, function()
			redraw(box)
		end)
		redraw(box)
	end

	local function add(at: Vector2?)
		if not back then
			return
		elseif #boxes >= Back.Most then
			host.onFull()
			return
		end
		local step = #boxes
		local box: TextLayout.Box = {
			text = "",
			x = if at then at.X else 0.5,
			y = if at then at.Y else Back.FirstHeight + step * Back.NextHeight,
			size = Back.StartSize,
			tilt = 0,
			ink = lastInk,
		}
		put(box)
		choose(box)
	end

	local function focus()
		if selected then
			noteBox:CaptureFocus()
			noteBox.CursorPosition = #noteBox.Text + 1
		end
	end

	local function focusWithKeyboard()
		if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
			focus()
		end
	end

	local function boxAt(point: Vector2, reach: number): TextLayout.Box?
		for index = #boxes, 1, -1 do
			local box = boxes[index]
			local label = labels[box]
			local offset = turned(point - centreOf(label), -box.tilt)
			local half = label.AbsoluteSize / 2 + Vector2.one * reach
			if math.abs(offset.X) <= half.X and math.abs(offset.Y) <= half.Y then
				return box
			end
		end
		return nil
	end

	local function begin(kind: "Move" | "Shape", input: InputObject, from: Vector2, box: TextLayout.Box)
		box.x, box.y = Layout.fit(back, labels[box], box)
		drag = {
			kind = kind,
			input = input,
			from = from,
			moved = false,
			x = box.x,
			y = box.y,
			size = box.size,
			tilt = box.tilt,
		}
	end

	local function resize(box: TextLayout.Box, size: number)
		box.size = math.clamp(size, Back.Smallest, Back.Largest)
		redraw(box)
	end

	local function tilt(box: TextLayout.Box, degrees: number)
		local straight = math.round(degrees / 90) * 90
		box.tilt = (if math.abs(degrees - straight) < Back.SnapTilt then straight else degrees) % 360
		redraw(box)
	end

	function Editor.press(input: InputObject): boolean
		if drag then
			return true
		end
		local point = pointOf(input)
		if not point then
			return false
		end
		local touch = input.UserInputType == Enum.UserInputType.Touch
		local width = back.AbsoluteSize.X
		if selected and handle.Visible then
			local away = (point - centreOf(handle)).Magnitude
			local grip = (if touch then Back.TouchGrip else Back.MouseGrip) * width
			if away <= grip and away < (point - centreOf(labels[selected])).Magnitude then
				begin("Shape", input, point, selected)
				return true
			end
		end
		local box = boxAt(point, (if touch then Back.TouchReach else Back.MouseReach) * width)
		if box then
			choose(box)
			begin("Move", input, point, box)
			return true
		end
		return false
	end

	function Editor.tap(at: Vector2?)
		local inside = at and at.X >= 0 and at.X <= 1 and at.Y >= 0 and at.Y <= 1
		if inside and selected and isBlank(selected) then
			selected.x, selected.y = at.X, at.Y
			redraw(selected)
			focus()
			return
		elseif selected or not inside then
			choose(nil)
			return
		end
		add(at)
		focus()
	end

	function Editor.open(onto: GuiObject, written: { TextLayout.Box }?, ink: number?)
		back = onto
		fresh = not written or #written == 0
		lastInk = ink or lastInk
		for _, box in written or {} do
			put(box)
		end
		handle = handleTemplate:Clone()
		handle.Visible = false
		handle.Parent = onto
	end

	function Editor.close()
		for _, label in labels do
			label:Destroy()
		end
		if handle then
			handle:Destroy()
		end
		back = nil
		handle = nil
		drag = nil
		table.clear(boxes)
		table.clear(labels)
		choose(nil)
		tools.Visible = false
	end

	function Editor.boxes(): { { any } }
		return Layout.encode(boxes)
	end

	local function withSelected(change: (TextLayout.Box) -> ())
		return function()
			if selected then
				change(selected)
				focusWithKeyboard()
			end
		end
	end

	UserInputService.InputChanged:Connect(function(input)
		local current, box = drag, selected
		if not current or not box or not back then
			return
		end
		local mouse = current.input.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement
		if input ~= current.input and not mouse then
			return
		end
		local point = pointOf(input)
		if not point then
			return
		end
		if not current.moved and (point - current.from).Magnitude < Back.DragStart * back.AbsoluteSize.X then
			return
		end
		current.moved = true
		if current.kind == "Move" then
			local moved = (point - current.from) / back.AbsoluteSize
			box.x, box.y = current.x + moved.X, current.y + moved.Y
			box.x, box.y = Layout.fit(back, labels[box], box)
			redraw(box)
			return
		end
		local centre = centreOf(labels[box])
		local before, after = current.from - centre, point - centre
		if before.Magnitude < LEAST_ARM or after.Magnitude < LEAST_ARM then
			return
		end
		local swing = math.deg(math.atan2(after.Y, after.X) - math.atan2(before.Y, before.X))
		resize(box, current.size * after.Magnitude / before.Magnitude)
		tilt(box, current.tilt + swing)
	end)

	UserInputService.InputEnded:Connect(function(input)
		local current = drag
		if not current then
			return
		end
		local mouse = current.input.UserInputType == Enum.UserInputType.MouseButton1
		if input == current.input or mouse and input.UserInputType == Enum.UserInputType.MouseButton1 then
			drag = nil
			if current.kind == "Move" and not current.moved then
				focus()
			else
				focusWithKeyboard()
			end
		end
	end)

	noteBox:GetPropertyChangedSignal("Text"):Connect(function()
		local length = utf8.len(noteBox.Text)
		if length and length > Back.Length then
			noteBox.Text = string.sub(noteBox.Text, 1, utf8.offset(noteBox.Text, Back.Length + 1) - 1)
		elseif selected and selected.text ~= noteBox.Text then
			selected.text = noteBox.Text
			redraw(selected)
		end
	end)

	local function drawCaret()
		caretFrom = os.clock()
		caretOn = true
		if selected then
			redraw(selected)
		end
	end

	noteBox:GetPropertyChangedSignal("CursorPosition"):Connect(drawCaret)
	noteBox.Focused:Connect(drawCaret)
	noteBox.FocusLost:Connect(drawCaret)

	tools:WaitForChild("Add").Activated:Connect(function()
		add()
		focus()
	end)
	tools:WaitForChild("Delete").Activated:Connect(withSelected(remove))
	local shape = tools:WaitForChild("Shape")
	shape:WaitForChild("Smaller").Activated:Connect(withSelected(function(box)
		resize(box, box.size - Back.SizeStep)
	end))
	shape:WaitForChild("Bigger").Activated:Connect(withSelected(function(box)
		resize(box, box.size + Back.SizeStep)
	end))
	shape:WaitForChild("Left").Activated:Connect(withSelected(function(box)
		tilt(box, box.tilt - Back.TiltStep)
	end))
	shape:WaitForChild("Right").Activated:Connect(withSelected(function(box)
		tilt(box, box.tilt + Back.TiltStep)
	end))

	for index, colour in Back.Inks do
		local button = swatch:Clone()
		button.Name = `Ink{index}`
		button.BackgroundColor3 = colour
		button.LayoutOrder = index
		button.Visible = true
		button.Activated:Connect(function()
			lastInk = index
			if selected then
				selected.ink = index
				redraw(selected)
				focusWithKeyboard()
			end
		end)
		button.Parent = inks
		swatches[index] = button
	end

	function Editor.show(showing: boolean)
		tools.Visible = showing
		local box = selected
		if handle then
			handle.Visible = showing and box ~= nil
		end
		if not showing then
			if noteBox:IsFocused() then
				noteBox:ReleaseFocus()
			end
			return
		end
		if fresh then
			fresh = false
			add()
			focusWithKeyboard()
			return
		end
		local lit = (os.clock() - caretFrom) // Back.CaretSeconds % 2 == 0
		if box and lit ~= caretOn and noteBox:IsFocused() then
			caretOn = lit
			redraw(box)
		end
		if host.placeBeside then
			host.placeBeside(tools)
		end
		local ink = if box then box.ink else lastInk
		for index, button in swatches do
			button.UIStroke.Enabled = index == ink
		end
		tools.Delete.Visible = box ~= nil
		shape.Visible = box ~= nil
		if box and back and handle then
			local label = labels[box]
			local corner = (centreOf(label) + turned(label.AbsoluteSize / 2, box.tilt)) / back.AbsoluteSize
			local inset = Back.HandleInset
			handle.Position =
				UDim2.fromScale(math.clamp(corner.X, inset, 1 - inset), math.clamp(corner.Y, inset, 1 - inset))
		end
	end

	Editor.close()

	return Editor
end

return TextEditor

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party"))
local Signs = require(script.Parent:WaitForChild("Signs"))
local TextEditor = require(script.Parent.Parent:WaitForChild("Photos"):WaitForChild("TextEditor"))

local Sign = Config.Sign
local GAP = 16
local EDGE = 12

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("SignEditor")
local photoViewer = player.PlayerGui:WaitForChild("PhotoGui"):WaitForChild("Viewer")
local hotbarBag = player.PlayerGui:WaitForChild("Hotbar"):WaitForChild("Bag")
local openButton = gui:WaitForChild("Open")
local panel = gui:WaitForChild("Panel")
local board = panel:WaitForChild("Board")
local face = board:WaitForChild("Face")
local rim = board:WaitForChild("Rim")
local tools = panel:WaitForChild("Tools")
local boards = tools:WaitForChild("Boards")
local swatch = boards:WaitForChild("Swatch")
local buttons = panel:WaitForChild("Buttons")
local note = panel:WaitForChild("Note")
local writeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Party_Write")
local noteColor = note.TextColor3
local noteText = note.Text

local editing: Tool? = nil
local chosenBoard = 1
local pressed = false
local sending = false
local held: Tool? = nil
local seen: { [Tool]: boolean } = {}

local function say(text: string?)
	note.Text = text or noteText
	note.TextColor3 = if text then note:GetAttribute("Alert") else noteColor
end

local function pointAt(at: Vector2): Vector2?
	local size = face.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		return nil
	end
	return (at - face.AbsolutePosition) / size
end

local function placeAround(panelTools: GuiObject)
	local scale = panelTools.UIScale
	local tall = panelTools.AbsoluteSize.Y / scale.Scale
	scale.Scale = math.min(1, (panel.AbsoluteSize.Y - EDGE * 2) / math.max(tall, 1))
	local corner = board.AbsolutePosition - panel.AbsolutePosition
	local size = board.AbsoluteSize
	panelTools.Position = UDim2.fromOffset(corner.X + size.X + GAP, math.max(EDGE, corner.Y))
	buttons.Position = UDim2.fromOffset(corner.X + size.X / 2, corner.Y + size.Y + GAP)
	note.Position = UDim2.fromOffset(corner.X + size.X / 2, corner.Y - GAP)
end

local editor = TextEditor.new({
	limits = Sign.Limits,
	layout = Signs.layout,
	noteBox = panel:WaitForChild("NoteBox"),
	tools = tools,
	ghost = Sign.Text.ghost,
	pointAt = pointAt,
	placeBeside = placeAround,
	onFull = function()
		say(Sign.Text.full)
	end,
})

local function infoOf(tool: Tool)
	return Config.Items[tool:GetAttribute("PartyItem")]
end

local function drawBoard()
	local info = editing and infoOf(editing)
	if not info then
		return
	end
	local color = info.Boards[chosenBoard]
	board.BackgroundColor3 = if info.Glows then board:GetAttribute("Dark") else color
	rim.Enabled = info.Glows == true
	rim.Color = color
	for _, button in boards:GetChildren() do
		if button:IsA("GuiButton") and button.Visible then
			button.UIStroke.Enabled = button.LayoutOrder == chosenBoard
		end
	end
end

local function fillBoards(info: any)
	for _, button in boards:GetChildren() do
		if button:IsA("GuiButton") and button ~= swatch then
			button:Destroy()
		end
	end
	for index, color in info.Boards do
		local button = swatch:Clone()
		button.Name = `Board{index}`
		button.BackgroundColor3 = color
		button.LayoutOrder = index
		button.Visible = true
		button.Activated:Connect(function()
			chosenBoard = index
			drawBoard()
		end)
		button.Parent = boards
	end
end

local function close()
	if editing then
		editing = nil
		editor.show(false)
		editor.close()
		panel.Visible = false
	end
end

local function isBusy(): boolean
	return photoViewer.Visible
		or player:GetAttribute("CameraUp")
		or player:GetAttribute("GameView")
		or player:GetAttribute("Down")
end

local function open(tool: Tool)
	if editing or isBusy() then
		return
	end
	local info = infoOf(tool)
	local words = tool:GetAttribute("Words")
	editing = tool
	chosenBoard = tool:GetAttribute("Board") or 1
	say(nil)
	fillBoards(info)
	drawBoard()
	panel.Visible = true
	editor.open(face, if words then Signs.layout.decode(words) else nil, info.Ink)
end

local function finish()
	local tool = editing
	if not tool or sending then
		return
	end
	sending = true
	say(Sign.Text.saving)
	local ok, done, problem = pcall(writeRemote.InvokeServer, writeRemote, tool, editor.boxes(), chosenBoard)
	sending = false
	if editing ~= tool then
		return
	elseif ok and done then
		close()
	else
		say(if ok and problem then problem else Sign.Text.failed)
	end
end

local function heldSign(): Tool?
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	local id = tool and tool:GetAttribute("PartyItem")
	return if id and Config.Items[id].Make == "Sign" then tool else nil
end

local function noticeHeld(tool: Tool?)
	held = tool
	if tool and not seen[tool] then
		seen[tool] = true
		tool.Destroying:Once(function()
			seen[tool] = nil
		end)
		tool.Activated:Connect(function()
			if not tool:GetAttribute("Words") then
				open(tool)
			end
		end)
		if not tool:GetAttribute("Words") then
			open(tool)
		end
	end
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

board.InputBegan:Connect(function(input)
	if editing and isPress(input) then
		pressed = editor.press(input)
	end
end)
board.Activated:Connect(function(input)
	if editing and not pressed then
		editor.tap(pointAt(Vector2.new(input.Position.X, input.Position.Y)))
	end
end)
buttons:WaitForChild("Done").Activated:Connect(finish)
buttons:WaitForChild("Cancel").Activated:Connect(close)
gui:WaitForChild("SignControls"):WaitForChild("Write").Pressed:Connect(function()
	if held and not UserInputService:GetFocusedTextBox() then
		open(held)
	end
end)

panel.Visible = false
RunService.PreRender:Connect(function()
	local tool = heldSign()
	if tool ~= held then
		noticeHeld(tool)
	end
	if editing and (editing ~= tool or isBusy()) then
		close()
	end
	openButton.Visible = tool ~= nil
		and tool:GetAttribute("Words") ~= nil
		and not editing
		and not isBusy()
		and not hotbarBag.Visible
	if editing then
		editor.show(true)
	end
end)

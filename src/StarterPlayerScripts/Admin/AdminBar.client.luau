--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local menu = (remotes:WaitForChild("Admin_Hello") :: RemoteFunction):InvokeServer()
if not menu.ok then
	return
end

local BarView = require(script.Parent.BarView)
local Completion = require(script.Parent.Completion)
local Freecam = require(script.Parent.Freecam)
local FreecamConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Freecam"))

local TOAST_SECONDS = 4
local CLICK_GRACE = 0.2
local MOST_HISTORY = 20

local runRemote = remotes:WaitForChild("Admin_Run") :: RemoteFunction
local box = BarView.box

local open = false
local running = false
local options: { Completion.Option } = {}
local picked = 1
local history: { string } = {}
local recalled = 0

local function refresh()
	options = Completion.read(menu, box.Text)
	picked = 1
	BarView.show(options, picked)
end

local function setText(text: string)
	box.Text = text
	box.CursorPosition = #text + 1
end

local function close()
	open = false
	BarView.panel.Visible = false
	box:ReleaseFocus()
end

local function focus()
	box:CaptureFocus()
	box.CursorPosition = #box.Text + 1
end

local function show()
	open = true
	recalled = 0
	BarView.hideToast()
	setText("")
	refresh()
	BarView.panel.Visible = true
	focus()
end

local function pick(index: number)
	local option = options[index]
	if option then
		setText(option.fill)
	end
end

local function toggleFreecam()
	if Freecam.isOn() then
		Freecam.stop()
		BarView.toast("Freecam off", true, TOAST_SECONDS)
		return
	end
	local problem = Freecam.start()
	BarView.toast(
		problem or FreecamConfig.Hint,
		if problem then false else nil,
		if problem then TOAST_SECONDS else FreecamConfig.HintSeconds
	)
end

local function remember(text: string)
	local known = table.find(history, text)
	if known then
		table.remove(history, known)
	end
	table.insert(history, 1, text)
	history[MOST_HISTORY + 1] = nil
end

local function run()
	local text = box.Text
	if running then
		return
	elseif string.match(text, "^%s*$") then
		close()
		return
	end
	running = true
	remember(text)
	local ok, reply = pcall(runRemote.InvokeServer, runRemote, text)
	running = false
	if not ok then
		reply = { ok = false, message = "The server didn't answer" }
	end
	if not reply.ok then
		if open then
			BarView.show({}, 1, reply.message)
			focus()
		else
			BarView.toast(reply.message, false, TOAST_SECONDS)
		end
		return
	end
	close()
	if reply.client == "Freecam" then
		toggleFreecam()
	else
		BarView.toast(reply.message, true, TOAST_SECONDS)
	end
end

local function recall(step: number)
	local index = math.clamp(recalled + step, 0, #history)
	if index ~= recalled then
		recalled = index
		setText(history[index] or "")
	end
end

box:GetPropertyChangedSignal("Text"):Connect(function()
	local text = box.Text
	local clean = string.gsub(string.gsub(text, "^%s*;", ""), "\t", "")
	if clean ~= text then
		setText(clean)
	elseif open then
		if text ~= history[recalled] then
			recalled = 0
		end
		refresh()
	end
end)

box.FocusLost:Connect(function(enterPressed: boolean)
	if not open then
		return
	elseif enterPressed then
		run()
		return
	end
	task.wait(CLICK_GRACE)
	if open and not box:IsFocused() and not running then
		close()
	end
end)

UserInputService.InputBegan:Connect(function(input: InputObject)
	local key = input.KeyCode
	local focused = UserInputService:GetFocusedTextBox()
	if key == Enum.KeyCode.Semicolon and not focused then
		show()
	elseif focused ~= box then
		return
	elseif key == Enum.KeyCode.Tab then
		pick(picked)
	elseif key == Enum.KeyCode.Up or key == Enum.KeyCode.Down then
		local step = if key == Enum.KeyCode.Down then 1 else -1
		if recalled > 0 or (step == -1 and box.Text == "" and picked == 1) then
			recall(-step)
		else
			picked = math.clamp(picked + step, 1, math.max(#options, 1))
			BarView.show(options, picked)
		end
	end
end)

for index, row in BarView.rows do
	row.button.MouseButton1Down:Connect(function()
		pick(BarView.firstShown(picked) + index - 1)
		task.defer(focus)
	end)
end

BarView.gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

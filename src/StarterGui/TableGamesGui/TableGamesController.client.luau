local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CardArt = require(ReplicatedStorage:WaitForChild("TableGames"):WaitForChild("CardArt"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TableGames"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))

local IDLE = Color3.fromRGB(38, 38, 44)
local WHITE = Color3.fromRGB(245, 245, 247)
local CAMERA_OFFSET = CFrame.new(0, 5, -12)
local CAMERA_TARGET = CFrame.new(0, 2, 0)
local BOTTOM_GAP = 18
local COLUMN_GAP = 6
local PILL_GAP = 8
local TWO_COLUMN_LIMIT = 4
local HAND_WIDTH = 760
local HAND_SHARE = 0.62
local EMPTY_CELL = "-"
local CARD_GAP = 6
local CARD_RAISE = 14
local CALL_GAP = 34
local FULL_SIZE_HEIGHT = 460

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local stateRemote = remotes:WaitForChild("TG_State")
local actionRemote = remotes:WaitForChild("TG_Action")

local player = Players.LocalPlayer
local gui = script.Parent
local pill = gui:WaitForChild("Pill")
local panel = gui:WaitForChild("Panel")
local header = panel:WaitForChild("Header")
local title = header:WaitForChild("Title")
local leave = header:WaitForChild("Leave")
local howTo = header:WaitForChild("HowTo")
local howToPill = gui:WaitForChild("HowTo")
local question = panel:WaitForChild("Question")
local detail = panel:WaitForChild("Detail")
local timerTrack = panel:WaitForChild("Timer")
local timerFill = timerTrack:WaitForChild("Fill")
local options = panel:WaitForChild("Options")
local status = panel:WaitForChild("Status")
local templates = gui:WaitForChild("Templates")
local template = templates:WaitForChild("Option")
local cardTemplate = templates:WaitForChild("Card")
local handTray = gui:WaitForChild("Hand")
local callButton = gui:WaitForChild("Call")
local panelScale = panel:WaitForChild("UIScale")
local handScale = handTray:WaitForChild("UIScale")
local barHud = player:WaitForChild("PlayerGui"):WaitForChild("BarHud")

local buttons = {}
local view = nil
local menuOpen = false
local shownKey = nil
local handCards = {}
local handKey = nil
local handGap = 0
local handGrowth = {}
local noticeUntil = 0

local function faceTheTable()
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and not Headset.on() then
		Workspace.CurrentCamera.CFrame =
			CFrame.lookAt((seat.CFrame * CAMERA_OFFSET).Position, (seat.CFrame * CAMERA_TARGET).Position)
	end
end

local function releaseSelection()
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

local function build(key: string, entries)
	if shownKey == key then
		return
	end
	shownKey = key
	releaseSelection()
	for _, button in buttons do
		button:Destroy()
	end
	table.clear(buttons)
	local columns = if #entries > TWO_COLUMN_LIMIT then 3 else 2
	for index, entry in entries do
		local button = template:Clone()
		button.LayoutOrder = index
		button.Size = UDim2.new(1 / columns, -COLUMN_GAP, 0, button.Size.Y.Offset)
		button.Label.Text = entry.text
		button.Voters.Text = entry.note or ""
		button.Voters.Visible = entry.note ~= nil
		button.BackgroundColor3 = entry.fill or IDLE
		button.Label.TextColor3 = entry.ink or WHITE
		button.Activated:Connect(entry.press)
		button.Parent = options
		table.insert(buttons, button)
	end
	if #buttons > 0 and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = buttons[1]
	end
end

local function clearHand()
	handKey = nil
	handTray.Visible = false
	for _, card in handCards do
		card:Destroy()
	end
	table.clear(handCards)
end

local function placeHand()
	local count = #handCards
	if count == 0 then
		return
	end
	local size = handCards[1].Size
	local width = size.X.Offset
	local room = math.min(HAND_WIDTH, Headset.room(gui).X * HAND_SHARE / handScale.Scale)
	local gap = if count > 1 then math.min(width + CARD_GAP, (room - width) / (count - 1)) else 0
	handGap = gap
	handTray.Size = UDim2.fromOffset(width + gap * (count - 1), size.Y.Offset + CARD_RAISE)
	for index, card in handCards do
		card.Position = UDim2.new(0, width / 2 + gap * (index - 1), 1, if card.Active then -CARD_RAISE else 0)
	end
end

local function pointedCard(): number?
	local count = #handCards
	local input = UserInputService.PreferredInput
	if count == 0 then
		return nil
	elseif input == Enum.PreferredInput.Gamepad then
		return table.find(handCards, GuiService.SelectedObject)
	elseif input ~= Enum.PreferredInput.KeyboardAndMouse then
		return nil
	end
	local mouse = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
	local across = (mouse.X - handTray.AbsolutePosition.X) / handScale.Scale
	if across < 0 or across > handTray.Size.X.Offset then
		return nil
	end
	local index = if handGap > 0 then math.min(across // handGap + 1, count) else 1
	local top = handCards[index].AbsolutePosition.Y
	local bottom = handTray.AbsolutePosition.Y + handTray.AbsoluteSize.Y
	return if mouse.Y >= top and mouse.Y <= bottom then index else nil
end

local function growHand(seconds: number)
	local pointed = pointedCard()
	local share = 1 - math.exp(-Config.Hand.HoverSpeed * seconds)
	for index, card in handCards do
		local growth = handGrowth[index] or 0
		growth += ((if index == pointed then 1 else 0) - growth) * share
		handGrowth[index] = growth
		card.Grow.Scale = 1 + (Config.Hand.HoverScale - 1) * growth
		card.ZIndex = if index == pointed then #handCards + 1 else index
	end
end

local function newHandCard(entry, index: number, id: number)
	local card = cardTemplate:Clone()
	CardArt.draw(card.Face, entry.card)
	local playable = view.active == true and entry.choice ~= nil
	card.Active = playable
	card.Selectable = playable
	card.Face.Shade.Visible = view.active == true and not playable
	card.ZIndex = index
	card.Activated:Connect(function()
		if playable and view and view.id == id and view.active then
			actionRemote:FireServer("Choose", id, entry.choice)
		end
	end)
	card.Parent = handTray
	return card
end

local function showHand()
	if not view.hand then
		clearHand()
		table.clear(handGrowth)
		return
	end
	local key = `{view.id}/{view.active}/{#view.hand}`
	if key == handKey then
		return
	end
	releaseSelection()
	clearHand()
	handKey = key
	for index, entry in view.hand do
		table.insert(handCards, newHandCard(entry, index, view.id))
	end
	handTray.Visible = true
	placeHand()
	growHand(0)
	if view.active and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		for _, card in handCards do
			if card.Active then
				GuiService.SelectedObject = card
				break
			end
		end
	end
end

local render

local function closeMenu()
	menuOpen = false
	render()
end

local function setText(label: TextLabel, text: string?)
	label.Text = text or ""
	label.Visible = label.Text ~= ""
end

local function write(new)
	title.Text = new.title
	setText(question, new.text)
	setText(detail, new.detail)
	setText(status, new.status)
	options.Visible = #buttons > 0
	leave.Text = if menuOpen then "Close" else "Leave"
	timerTrack.Visible = new.endsAt ~= nil
end

local function showMenu()
	local entries = {}
	for _, key in Config.Order do
		local info = Config.Games[key]
		table.insert(entries, {
			text = info.Name,
			note = info.About,
			press = function()
				actionRemote:FireServer("Start", key)
			end,
		})
	end
	build("menu", entries)
	write({ title = "Play a Game", status = "Everyone at the table gets asked" })
end

local function showQuestionMenu()
	local entries = {}
	for _, kind in Config.Questions.Kinds do
		table.insert(entries, {
			text = kind.Key,
			ink = kind.Color,
			press = function()
				actionRemote:FireServer("Ask", kind.Key)
				closeMenu()
			end,
		})
	end
	table.insert(entries, {
		text = "Stop Asking",
		press = function()
			actionRemote:FireServer("PutAway")
			closeMenu()
		end,
	})
	build("questions", entries)
	write({ title = view.title, status = "Pick what the table gets asked" })
end

local function showBottleMenu()
	build("bottle", {
		{
			text = "Spin",
			press = function()
				actionRemote:FireServer("Spin")
				closeMenu()
			end,
		},
		{
			text = "Put It Away",
			press = function()
				actionRemote:FireServer("PutAway")
				closeMenu()
			end,
		},
	})
	write({ title = view.title, status = "It picks someone at the table" })
end

local function showInvite()
	build("invite", {
		{
			text = "Join",
			press = function()
				actionRemote:FireServer("Join")
			end,
		},
		{
			text = "Not Now",
			press = function()
				actionRemote:FireServer("Leave")
			end,
		},
	})
	write(view)
end

local function addCells(entries)
	for cell = 1, #view.board do
		local mark = string.sub(view.board, cell, cell)
		table.insert(entries, {
			text = if mark == EMPTY_CELL then "" else mark,
			ink = Config.TicTacToe.Colors[mark],
			press = function()
				if view and view.active and mark == EMPTY_CELL then
					actionRemote:FireServer("Choose", view.id, cell)
				end
			end,
		})
	end
end

local function addColumns(entries)
	for column = 1, view.columns do
		table.insert(entries, {
			text = tostring(column),
			press = function()
				if view and view.active then
					actionRemote:FireServer("Choose", view.id, column)
				end
			end,
		})
	end
end

local function showPlay()
	local entries = {}
	if view.active and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		if view.board then
			addCells(entries)
		elseif view.columns then
			addColumns(entries)
		end
	end
	for index, text in view.options or {} do
		table.insert(entries, {
			text = text,
			fill = view.tints and view.tints[index],
			press = function()
				if view and view.active then
					actionRemote:FireServer("Choose", view.id, index)
				end
			end,
		})
	end
	build(`play{view.id}/{#entries}`, entries)
	for _, button in buttons do
		button.Active = view.active == true
		button.Selectable = button.Active
		button.AutoButtonColor = button.Active
	end
	if not view.active then
		releaseSelection()
	end
	write(view)
	showHand()
end

function render()
	local mode = view and view.mode
	local idle = mode == "idle" or mode == "open"
	pill.Visible = idle and not menuOpen
	panel.Visible = view ~= nil and (not idle or menuOpen)
	howTo.Visible = view ~= nil and view.game ~= nil
	howToPill.Visible = pill.Visible and howTo.Visible
	if mode ~= "play" then
		clearHand()
	end
	callButton.Visible = view ~= nil and view.call ~= nil
	callButton.Text = view and view.call or ""
	if pill.Visible then
		pill.Text = if view.notice and os.clock() < noticeUntil
			then view.notice
			elseif view.joinable then `Join {view.joinable}`
			elseif mode == "open" then view.title
			else "Play a Game"
	end
	if not panel.Visible then
		shownKey = nil
		releaseSelection()
	elseif mode == "open" and view.game == "Bottle" then
		showBottleMenu()
	elseif mode == "open" then
		showQuestionMenu()
	elseif idle then
		showMenu()
	elseif mode == "invite" then
		showInvite()
	elseif mode == "lobby" then
		build("lobby", {})
		write(view)
	else
		showPlay()
	end
end

stateRemote.OnClientEvent:Connect(function(new)
	local was = view and view.mode
	view = new
	if not new or new.mode ~= was or new.joinable then
		menuOpen = false
	end
	if new and new.mode ~= was and (new.mode == "play" or new.mode == "open") then
		faceTheTable()
	end
	if new and new.notice then
		noticeUntil = os.clock() + Config.NoticeSeconds
		task.delay(Config.NoticeSeconds, render)
	end
	render()
end)

pill.Activated:Connect(function()
	if not view then
		return
	elseif view.joinable then
		actionRemote:FireServer("Join")
	else
		menuOpen = true
		render()
	end
end)

callButton.Activated:Connect(function()
	actionRemote:FireServer("Call")
end)

leave.Activated:Connect(function()
	if menuOpen then
		closeMenu()
	else
		actionRemote:FireServer("Leave")
	end
end)

RunService.PreRender:Connect(function(seconds: number)
	growHand(seconds)
	if not view then
		return
	end
	local bottom = barHud:GetAttribute("StackTop") or BOTTOM_GAP
	pill.Position = UDim2.new(0.5, 0, 1, -bottom)
	howToPill.Position = UDim2.new(0.5, -pill.AbsoluteSize.X / 2 - PILL_GAP, 1, -bottom)
	handTray.Position = UDim2.new(0.5, 0, 1, -bottom)
	callButton.Position = UDim2.new(0.5, 0, 1, -bottom - handTray.Size.Y.Offset * handScale.Scale - CALL_GAP)
	if view.endsAt then
		local left = math.clamp((view.endsAt - Workspace:GetServerTimeNow()) / view.length, 0, 1)
		timerFill.Size = UDim2.fromScale(left, 1)
	end
end)

local function fitScreen()
	local scale = math.min(1, Headset.room(gui).Y / FULL_SIZE_HEIGHT)
	panelScale.Scale = scale
	handScale.Scale = scale
	placeHand()
end

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()

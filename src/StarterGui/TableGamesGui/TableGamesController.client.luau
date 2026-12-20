local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("TableGames"))

local IDLE = Color3.fromRGB(38, 38, 44)
local CHOSEN = Color3.fromRGB(88, 70, 190)
local CAMERA_OFFSET = CFrame.new(0, 5, -12)
local CAMERA_TARGET = CFrame.new(0, 2, 0)
local BOTTOM_GAP = 18
local STACK_GAP = 10
local COLUMN_GAP = 6
local PILL_GAP = 8
local TWO_COLUMN_LIMIT = 4
local RED = Color3.fromRGB(196, 38, 52)
local INK = Color3.fromRGB(24, 22, 30)
local PAPER = Color3.fromRGB(226, 220, 210)
local PAPER_DIM = Color3.fromRGB(128, 124, 122)
local HAND_WIDTH = 760
local HAND_SHARE = 0.62
local CARD_GAP = 6
local CARD_RAISE = 14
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
local panelScale = panel:WaitForChild("UIScale")
local handScale = handTray:WaitForChild("UIScale")
local barActions = player:WaitForChild("PlayerGui"):WaitForChild("BarHud"):WaitForChild("Actions")

local bottlePill = player.PlayerGui:WaitForChild("BottleMenu"):WaitForChild("Pill")

local buttons = {}
local view = nil
local menuOpen = false
local shownKey = nil
local handCards = {}
local handKey = nil
local noticeUntil = 0

local function faceTheTable()
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat then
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
	local width = cardTemplate.Size.X.Offset
	local room = math.min(HAND_WIDTH, gui.AbsoluteSize.X * HAND_SHARE / handScale.Scale)
	local gap = if count > 1 then math.min(width + CARD_GAP, (room - width) / (count - 1)) else 0
	handTray.Size = UDim2.fromOffset(width + gap * (count - 1), handTray.Size.Y.Offset)
	for index, card in handCards do
		card.Position = UDim2.new(0, gap * (index - 1), 1, if card.Active then -CARD_RAISE else 0)
	end
end

local function newHandCard(entry, index: number, id: number)
	local card = cardTemplate:Clone()
	local rank = string.match(entry.text, "^%w+")
	local suit = string.sub(entry.text, #rank + 1)
	local color = if suit == "♥" or suit == "♦" then RED else INK
	for name, text in { Rank = rank, Corner = suit, Suit = suit } do
		card[name].Text = text
		card[name].TextColor3 = color
	end
	local playable = view.active == true and entry.choice ~= nil
	card.Active = playable
	card.Selectable = playable
	card.BackgroundColor3 = if playable or not view.active then PAPER else PAPER_DIM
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
	if view.active and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		for _, card in handCards do
			if card.Active then
				GuiService.SelectedObject = card
				break
			end
		end
	end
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
	write({ title = "Play a game", status = "Everyone at the table gets asked" })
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
			text = "Not now",
			press = function()
				actionRemote:FireServer("Leave")
			end,
		},
	})
	write(view)
end

local function showPlay()
	local entries = {}
	for index, text in view.options or {} do
		table.insert(entries, {
			text = text,
			press = function()
				if view and view.active then
					actionRemote:FireServer("Choose", view.id, index)
				end
			end,
		})
	end
	build(`play{view.id}/{#entries}`, entries)
	for index, button in buttons do
		local names = view.votes and view.votes[index]
		button.BackgroundColor3 = if view.choice == index then CHOSEN else IDLE
		button.Active = view.active == true
		button.Selectable = button.Active
		button.AutoButtonColor = button.Active
		setText(button.Voters, names and table.concat(names, ", "))
	end
	if not view.active then
		releaseSelection()
	end
	write(view)
	showHand()
end

local function render()
	local mode = view and view.mode
	local idle = mode == "idle"
	pill.Visible = idle and not menuOpen
	panel.Visible = view ~= nil and (not idle or menuOpen)
	if mode ~= "play" then
		clearHand()
	end
	if pill.Visible then
		pill.Text = if view.notice and os.clock() < noticeUntil
			then view.notice
			elseif view.joinable then `Join {view.joinable}`
			else "Play a game"
	end
	if not panel.Visible then
		shownKey = nil
		releaseSelection()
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
	if not new or new.mode ~= "idle" or new.joinable then
		menuOpen = false
	end
	if new and new.mode == "play" and was ~= "play" then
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

leave.Activated:Connect(function()
	if menuOpen then
		menuOpen = false
		render()
	else
		actionRemote:FireServer("Leave")
	end
end)

RunService.PreRender:Connect(function()
	if not view then
		return
	end
	local lift = if barActions.Visible then barActions.AbsoluteSize.Y + STACK_GAP else 0
	local beside = if bottlePill.Visible then (bottlePill.AbsoluteSize.X + PILL_GAP) / 2 else 0
	pill.Position = UDim2.new(0.5, -beside, 1, -BOTTOM_GAP - lift)
	handTray.Position = UDim2.new(0.5, 0, 1, -BOTTOM_GAP - lift)
	if view.endsAt then
		local left = math.clamp((view.endsAt - Workspace:GetServerTimeNow()) / view.length, 0, 1)
		timerFill.Size = UDim2.fromScale(left, 1)
	end
end)

local function fitScreen()
	local scale = math.min(1, gui.AbsoluteSize.Y / FULL_SIZE_HEIGHT)
	panelScale.Scale = scale
	handScale.Scale = scale
	placeHand()
end

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()

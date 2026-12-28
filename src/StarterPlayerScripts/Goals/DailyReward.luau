local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Amounts = require(ReplicatedStorage:WaitForChild("Goals"):WaitForChild("Amounts"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Goals"))
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))

local DAY_SECONDS = 86400
local DIM_TEXT = Color3.fromRGB(176, 172, 196)
local CASH_TEXT = Color3.fromRGB(132, 230, 166)
local WHITE = Color3.fromRGB(245, 245, 247)
local QUIET_FILL = 0.92
local TICK_SECONDS = 0.25
local Text = Config.Text

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("DailyReward")
local openButton = gui:WaitForChild("Open")
local panel = gui:WaitForChild("Panel")
local claimButton = panel:WaitForChild("Claim")
local countdown = panel:WaitForChild("Countdown")
local template = gui:WaitForChild("Templates"):WaitForChild("Day")

type State = { streak: number, ready: boolean }

local DailyReward = {}

local open = false
local state: State? = nil
local days: { TextButton } = {}
local requestClaim: () -> ()

local function clockText(): string
	local left = DAY_SECONDS - math.floor(workspace:GetServerTimeNow()) % DAY_SECONDS
	return string.format("%d:%02d:%02d", left // 3600, left % 3600 // 60, left % 60)
end

local function drawClock()
	local time = clockText()
	countdown.Time.Text = time
	openButton.Label.Text = if state and state.ready then Text.Claim else time
end

local function drawDays(now: State)
	local length = #Config.Login
	local done = now.streak % length
	if not now.ready and now.streak > 0 then
		done = (now.streak - 1) % length + 1
	end
	local before = now.streak - done
	for index, card in days do
		local isNext = now.ready and index == done + 1
		local isDone = index <= done
		card.Title.Text = string.format(Text.Day, before + index)
		card.Title.TextColor3 = if isNext then WHITE else DIM_TEXT
		card.Cash.TextColor3 = if isNext then WHITE else CASH_TEXT
		card.Cash.TextTransparency = if isDone then 0.5 else 0
		card.Label.Text = if isDone then Text.Claimed else ""
		card.Label.TextColor3 = DIM_TEXT
		card.Fill.BackgroundTransparency = if isNext then 0 else QUIET_FILL
		card.Fill.Ring.Enabled = isNext
		card.Active = isNext
	end
	local cash = Config.Login[done % length + 1]
	MenuKit.setButton(claimButton, `{Text.Claim} {Amounts.format(cash, "Cash")}`, true)
	claimButton.Visible = now.ready
	countdown.Visible = not now.ready
end

local function setOpen(value: boolean)
	open = value and MenuKit.isReady() and state ~= nil
	gui:SetAttribute("Open", open)
	panel.Visible = open
	local selected = GuiService.SelectedObject
	if open then
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = if claimButton.Visible then claimButton else panel.Close
		end
	elseif selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

local function close()
	setOpen(false)
end

local function claim()
	if open and state and state.ready then
		requestClaim()
	end
end

local function greet()
	while not player:GetAttribute("EnteredAt") or not gui.Enabled or not state do
		task.wait(0.5)
	end
	task.wait(Config.OpenAfterSeconds)
	while (state :: State).ready and not open do
		if MenuKit.isReady() then
			setOpen(true)
		end
		task.wait(0.5)
	end
	while open do
		task.wait(0.5)
	end
	gui:SetAttribute("Greeted", true)
end

function DailyReward.update(new: State)
	local claimed = state ~= nil and state.ready and not new.ready
	state = new
	openButton.Badge.Visible = new.ready
	drawDays(new)
	drawClock()
	if claimed and open then
		task.delay(Config.ClosesAfterClaim, close)
	end
end

function DailyReward.start(onClaim: () -> ())
	requestClaim = onClaim
	for index, cash in Config.Login do
		local card = template:Clone()
		card.LayoutOrder = index
		card.Cash.Text = Amounts.format(cash, "Cash")
		card.Visible = true
		card.Activated:Connect(function()
			if card.Active then
				claim()
			end
		end)
		card.Parent = panel.Days
		days[index] = card
	end
	claimButton.Activated:Connect(claim)
	openButton.Activated:Connect(function()
		setOpen(not open)
	end)
	panel:WaitForChild("Close").Activated:Connect(close)
	RunService.PreRender:Connect(function()
		local ready = MenuKit.isReady()
		openButton.Visible = ready and state ~= nil
		if open and not ready then
			close()
		end
	end)
	MenuKit.closeForOthers(gui, close)
	MenuKit.dock(openButton)
	MenuKit.fitScreen(gui, panel)
	task.spawn(greet)
	task.spawn(function()
		while true do
			drawClock()
			task.wait(TICK_SECONDS)
		end
	end)
end

return DailyReward

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Amounts = require(ReplicatedStorage:WaitForChild("Goals"):WaitForChild("Amounts"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Goals"))
local DailyReward = require(script.Parent:WaitForChild("DailyReward"))
local GoalPopup = require(script.Parent:WaitForChild("GoalPopup"))
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))
local Titles = require(ReplicatedStorage.Config:WaitForChild("Titles"))

local DAY_SECONDS = 86400
local DIM_TEXT = Color3.fromRGB(176, 172, 196)
local WHITE = Color3.fromRGB(245, 245, 247)
local IDLE_TAB = 0.88
local PAID = Color3.fromRGB(132, 230, 166)
local NEXT_CHIP = 0.84
local IDLE_CHIP = 0.94
local Text = Config.Text

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("Goals")
local openButton = gui:WaitForChild("Open")
local panel = gui:WaitForChild("Panel")
local dailyPage = panel:WaitForChild("DailyPage")
local awardsPage = panel:WaitForChild("AwardsPage")
local templates = gui:WaitForChild("Templates")
local toggle = gui:WaitForChild("GoalsControls"):WaitForChild("Toggle")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local stateRemote = remotes:WaitForChild("Goals_State") :: RemoteEvent
local actionRemote = remotes:WaitForChild("Goals_Action") :: RemoteEvent

local open = false
local page = "Daily"
local state: any = nil
local quests: { Frame } = {}
local awards: { [string]: Frame } = {}
local allRow: any = nil
local tabs = {
	Daily = { button = panel:WaitForChild("Daily"), page = dailyPage },
	Awards = { button = panel:WaitForChild("Awards"), page = awardsPage },
}

local function titleFor(id: string): any
	for _, item in Titles.Items do
		if item.Achievement == id then
			return item
		end
	end
	return nil
end

local function tierOf(id: string): (any, boolean)
	local info = Config.Achievements[id]
	local claimed = state.achievements[id].claimed
	local tier = info.Tiers[claimed + 1]
	return tier or info.Tiers[#info.Tiers], tier == nil
end

local function countReady(): number
	local count = 0
	for _, quest in state.quests do
		if not quest.claimed and quest.have >= Config.Quests[quest.id].Goal then
			count += 1
		end
	end
	for _, id in Config.Achievements.Order do
		local tier, finished = tierOf(id)
		if not finished and state.achievements[id].have >= tier[1] then
			count += 1
		end
	end
	return count
end

local function drawRow(
	row,
	have: number,
	goal: number,
	show: string?,
	cash: number,
	finished: boolean,
	claimed: boolean
)
	local ready = have >= goal and not claimed
	local shown = math.clamp(have, 0, goal)
	row.Track.Fill.Size = UDim2.fromScale(shown / goal, 1)
	row.Count.Text = `{Amounts.format(if finished then have else shown, show)} / {Amounts.format(goal, show)}`
	local text = if finished
		then Text.Finished
		elseif claimed then Text.Claimed
		elseif ready then `{Text.Claim} {Amounts.format(cash, "Cash")}`
		else Amounts.format(cash, "Cash")
	MenuKit.setButton(row.Claim, text, ready)
	row.Claim.Active = ready
end

local function drawQuests()
	for index, row in quests do
		local quest = state.quests[index]
		row.Visible = quest ~= nil
		if quest then
			local info = Config.Quests[quest.id]
			row.Title.Text = info.Name
			drawRow(row, quest.have, info.Goal, info.Show, info.Cash, false, quest.claimed)
		end
	end
end

local function drawReward(chip, got: boolean, isNext: boolean)
	chip.BackgroundColor3 = if got then PAID else WHITE
	chip.BackgroundTransparency = if got or isNext then NEXT_CHIP else IDLE_CHIP
	chip.UIStroke.Enabled = isNext
end

local function drawTitle(row, got: boolean, isNext: boolean)
	local chip = row.Rewards:FindFirstChild("Title")
	if chip then
		drawReward(chip, got, isNext)
		chip.Kind.Text = `{if got then Text.Got else ""}{Text.Title}`
		chip.Kind.TextColor3 = if got then PAID else DIM_TEXT
	end
end

local function drawAll()
	local done = 0
	for _, id in Config.Achievements.Order do
		local _, finished = tierOf(id)
		done += if finished then 1 else 0
	end
	local goal = #Config.Achievements.Order
	allRow.Track.Fill.Size = UDim2.fromScale(done / goal, 1)
	allRow.Count.Text = `{done} / {goal}`
	drawTitle(allRow, done == goal, done < goal)
end

local function drawAwards()
	drawAll()
	for id, row in awards do
		local info = Config.Achievements[id]
		local mine = state.achievements[id]
		local tier, finished = tierOf(id)
		drawRow(row, mine.have, tier[1], info.Show, tier[2], finished, finished)
		row.Claim.Visible = not finished and mine.have >= tier[1]
		for index, step in info.Tiers do
			local chip = row.Rewards[index]
			local got = index <= mine.claimed
			local isNext = index == mine.claimed + 1
			drawReward(chip, got, isNext)
			chip.Amount.Text = `{if got then Text.Got else ""}{Amounts.format(step[2], "Cash")}`
			chip.Amount.TextColor3 = if got then PAID elseif isNext then WHITE else DIM_TEXT
		end
		drawTitle(row, finished, mine.claimed == #info.Tiers - 1)
	end
end

local function drawResets()
	local left = DAY_SECONDS - os.time() % DAY_SECONDS
	dailyPage.Resets.Text = string.format(Text.Resets, Amounts.clock(left))
end

local function draw()
	for name, tab in tabs do
		tab.page.Visible = name == page
		tab.button.Fill.BackgroundTransparency = if name == page then 0 else IDLE_TAB
		tab.button.Label.TextColor3 = if name == page then WHITE else DIM_TEXT
	end
	if not state then
		return
	end
	local ready = countReady()
	openButton.Badge.Visible = ready > 0
	openButton.Badge.Text = tostring(ready)
	if open then
		drawResets()
		drawQuests()
		drawAwards()
	end
end

local function setOpen(value: boolean)
	open = value and MenuKit.isReady() and state ~= nil
	gui:SetAttribute("Open", open)
	panel.Visible = open
	local selected = GuiService.SelectedObject
	if open then
		draw()
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = tabs[page].button
		end
	elseif selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

local function close()
	setOpen(false)
end

local function announce(before: any)
	for index, quest in state.quests do
		local old = before.quests[index]
		local info = Config.Quests[quest.id]
		if old and old.id == quest.id and old.have < info.Goal and quest.have >= info.Goal then
			task.spawn(GoalPopup.add, Text.QuestDone, info.Name, Amounts.format(info.Cash, "Cash"))
		end
	end
	for _, id in Config.Achievements.Order do
		local tier, finished = tierOf(id)
		local info = Config.Achievements[id]
		if not finished and before.achievements[id].have < tier[1] and state.achievements[id].have >= tier[1] then
			local reward = Amounts.format(tier[2], "Cash")
			local title = if tier == info.Tiers[#info.Tiers] then titleFor(id) else nil
			if title then
				reward = string.format(Text.WithTitle, reward, title.Name)
			end
			task.spawn(GoalPopup.add, Text.AchievementDone, info.Name, reward)
		end
	end
end

local function makeRow(template: Instance, parent: Instance, order: number, claim: () -> ()): Frame
	local row = template:Clone()
	row.LayoutOrder = order
	row.Visible = true
	row.Claim.Activated:Connect(function()
		if row.Claim.Active then
			claim()
		end
	end)
	row.Parent = parent
	return row
end

for index = 1, Config.QuestsPerDay do
	quests[index] = makeRow(templates.QuestRow, dailyPage.Quests, index, function()
		actionRemote:FireServer("Quest", index)
	end)
end

local function addReward(row, name: string | number, order: number)
	local chip = templates.Reward:Clone()
	chip.Name = name
	chip.LayoutOrder = order
	chip.Visible = true
	chip.Parent = row.Rewards
	return chip
end

local function addTitle(row, item, order: number)
	local chip = addReward(row, "Title", order)
	chip.Kind.Visible = true
	chip.Amount.Text = item.Text
	chip.Amount.FontFace = item.Font
	chip.Amount.TextColor3 = item.Color
	if item.Fill then
		local fill = Instance.new("UIGradient")
		fill.Color = item.Fill
		fill.Rotation = 90
		fill.Parent = chip.Amount
	end
end

local function makeAward(order: number, info, claim: () -> ()): Frame
	local row = makeRow(templates.Row, awardsPage, order, claim)
	row.Size -= UDim2.fromOffset(12, 0)
	row.Title.Text = info.Name
	row.About.Text = info.About
	return row
end

allRow = makeAward(0, Config.Achievements.All, function() end)
allRow.Claim.Visible = false
addTitle(allRow, Titles.Items.Legend, 1)

for order, id in Config.Achievements.Order do
	local info = Config.Achievements[id]
	local row = makeAward(order, info, function()
		actionRemote:FireServer("Achievement", id)
	end)
	for index in info.Tiers do
		addReward(row, index, index)
	end
	local title = titleFor(id)
	if title then
		addTitle(row, title, #info.Tiers + 1)
	end
	awards[id] = row
end

for name, tab in tabs do
	tab.button.Activated:Connect(function()
		page = name
		draw()
	end)
end
openButton.Activated:Connect(function()
	setOpen(not open)
end)
toggle.Pressed:Connect(function()
	if not UserInputService:GetFocusedTextBox() then
		setOpen(not open)
	end
end)
panel:WaitForChild("Close").Activated:Connect(close)
DailyReward.start(function()
	actionRemote:FireServer("Login")
end)
stateRemote.OnClientEvent:Connect(function(new)
	local before = state
	state = new
	DailyReward.update(new)
	if before then
		announce(before)
	end
	draw()
end)

RunService.PreRender:Connect(function()
	local ready = MenuKit.isReady()
	openButton.Visible = ready
	if open and not ready then
		close()
	end
end)

MenuKit.closeForOthers(gui, close)
MenuKit.dock(openButton)
MenuKit.fitScreen(gui, panel)
draw()

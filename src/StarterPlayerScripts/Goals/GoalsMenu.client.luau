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
local EMPTY_PIP = 0.8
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
local tabs = {
	Daily = { button = panel:WaitForChild("Daily"), page = dailyPage },
	Awards = { button = panel:WaitForChild("Awards"), page = awardsPage },
}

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

local function drawAwards()
	for id, row in awards do
		local info = Config.Achievements[id]
		local mine = state.achievements[id]
		local tier, finished = tierOf(id)
		drawRow(row, mine.have, tier[1], info.Show, tier[2], finished, finished)
		for index in info.Tiers do
			row.Pips[index].BackgroundTransparency = if index <= mine.claimed then 0 else EMPTY_PIP
		end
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
			task.spawn(GoalPopup.add, Text.AchievementDone, info.Name, Amounts.format(tier[2], "Cash"))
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
local function aboutText(id: string): string
	local about = Config.Achievements[id].About
	for _, item in Titles.Items do
		if item.Achievement == id then
			return string.format(Titles.RowText, about, item.Name)
		end
	end
	return about
end

for order, id in Config.Achievements.Order do
	local info = Config.Achievements[id]
	local row = makeRow(templates.Row, awardsPage, order, function()
		actionRemote:FireServer("Achievement", id)
	end)
	row.Size -= UDim2.fromOffset(12, 0)
	row.Title.Text = info.Name
	row.About.Text = aboutText(id)
	for index in info.Tiers do
		local pip = templates.Pip:Clone()
		pip.Name = index
		pip.LayoutOrder = index
		pip.Visible = true
		pip.Parent = row.Pips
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

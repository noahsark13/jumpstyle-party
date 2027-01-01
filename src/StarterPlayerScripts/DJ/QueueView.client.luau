local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))
local MusicConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ"))
local Passes = require(ReplicatedStorage.Config:WaitForChild("Passes"))

local Config = MusicConfig.Queue
local ROW = "DJRow"
local HEADSHOT = "rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"
local SUFFIXES = { "st", "nd", "rd" }
local DRAW_SECONDS = 0.2
local CURRENT_SPACE = 72
local AD_SPACE = 76
local AFTER_SONGS = 1000

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local card = playerGui:WaitForChild("DJQueue"):WaitForChild("Card")
local timer = playerGui:WaitForChild("DJGui"):WaitForChild("Top"):WaitForChild("Timer")
local music = playerGui:WaitForChild("Music")
local buttonLabel = music:WaitForChild("Open"):WaitForChild("Label")
local panel = music:WaitForChild("Panel")
local current = panel:WaitForChild("Current")
local list = panel:WaitForChild("Line")
local header = panel:WaitForChild("LineHeader")
local empty = panel:WaitForChild("Empty")
local ad = panel:WaitForChild("Ad")
local mainButton = panel:WaitForChild("Main")
local rowTemplate = music:WaitForChild("Templates"):WaitForChild("Row")
local shopGui = playerGui:WaitForChild("ShopMenu")
local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_Queue") :: RemoteEvent

local timerColor = timer.TextColor3
local headerPlace = header.Position
local emptyPlace = empty.Position
local listPlace = list.Position
local listSize = list.Size
local state = { line = {} }

local function isMe(person): boolean
	return person ~= nil and person.id == player.UserId
end

local function mayDJ(): boolean
	return player:GetAttribute("DJ") == true or (Passes.DJ.PassId == 0 and not RunService:IsStudio())
end

local function myPlace(): number?
	for index, person in state.line do
		if isMe(person) then
			return index
		end
	end
	return nil
end

local function isFree(): boolean
	return not state.dj and not state.held and (not state.called or isMe(state.called))
end

local function ordinal(place: number): string
	local teens = place % 100 >= 11 and place % 100 <= 13
	return `{place}{if teens then "th" else SUFFIXES[place % 10] or "th"}`
end

local function secondsTo(moment: number): number
	return math.max(0, math.ceil(moment - Workspace:GetServerTimeNow()))
end

local function clock(moment: number): string
	local left = secondsTo(moment)
	return string.format("%d:%02d", left // 60, left % 60)
end

local function benchedFor(): number
	local ends = player:GetAttribute("DJBenchedUntil")
	return if type(ends) == "number" then secondsTo(ends) else 0
end

local function drawCard()
	local isCalled = isMe(state.called)
	local isNext = isMe(state.line[1]) and state.setEnds ~= nil and secondsTo(state.setEnds) <= Config.WarnSeconds
	card.Visible = isCalled or isNext
	if isCalled then
		card.Title.Text = Config.CalledTitle
	elseif isNext then
		card.Title.Text = string.format(Config.NextTitle, clock(state.setEnds))
	end
end

local function drawTimer()
	timer.Visible = isMe(state.dj) and state.setEnds ~= nil
	if timer.Visible then
		timer.Text = string.format(Config.TimerText, clock(state.setEnds))
		timer.TextColor3 = if secondsTo(state.setEnds) <= Config.WarnSeconds
			then timer:GetAttribute("EndingColor")
			else timerColor
	end
end

local function drawButton()
	local place = myPlace()
	local text = MusicConfig.Menu.ButtonText
	if place then
		text = ordinal(place)
	elseif isMe(state.called) then
		text = clock(state.calledEnds)
	end
	buttonLabel.Text = text
end

local function drawCurrent()
	local person = state.dj or state.called
	if not person then
		return
	end
	current.Picture.Image = string.format(HEADSHOT, person.id)
	current.Info.Title.Text = person.name
	if not state.dj then
		current.Info.About.Text = Config.OnTheWayText
	elseif state.setEnds then
		current.Info.About.Text = string.format(Config.TimeLeftText, clock(state.setEnds))
	else
		current.Info.About.Text = Config.PlayingText
	end
end

local function drawMode()
	local hasDJ = state.dj ~= nil or state.called ~= nil
	local up = UDim2.fromOffset(0, if hasDJ then 0 else CURRENT_SPACE)
	current.Visible = hasDJ
	ad.Visible = not mayDJ()
	header.Text = if hasDJ then Config.QueueText else MusicConfig.Requests.WaitingText
	header.Position = headerPlace - up
	empty.Position = emptyPlace - up
	list.Position = listPlace - up
	list.Size = listSize + up - UDim2.fromOffset(0, if ad.Visible then AD_SPACE else 0)
	music:SetAttribute("HasDJ", hasDJ)
	music:SetAttribute("IsDJ", isMe(state.dj))
end

local function drawClocks()
	drawCard()
	drawTimer()
	drawButton()
	drawCurrent()
end

local function drawRows()
	MenuKit.clearRows(list, ROW)
	for index, person in state.line do
		local row = rowTemplate:Clone()
		row.Name = ROW
		row.LayoutOrder = AFTER_SONGS + index
		row.Place.Text = tostring(index)
		row.Picture.Image = string.format(HEADSHOT, person.id)
		row.Person.Title.Text = if isMe(person) then Config.YouText else person.name
		row.Person.Badge.Visible = person.vip
		row.BackgroundTransparency = if isMe(person) then Config.MyRowFade else Config.RowFade
		row.Visible = true
		row.Parent = list
	end
end

local function drawMain()
	local text = if isFree() then Config.TakeText else Config.JoinText
	if not mayDJ() then
		text = Config.PassText
	elseif isMe(state.dj) then
		text = Config.StopText
	elseif isMe(state.called) then
		text = Config.SkipText
	elseif myPlace() then
		text = Config.LeaveText
	end
	local isBenched = mayDJ() and benchedFor() > 0
	if isBenched then
		text = string.format(Config.BenchedText, clock(player:GetAttribute("DJBenchedUntil")))
	end
	MenuKit.setButton(mainButton, text, not isBenched)
end

local function draw()
	drawMode()
	drawClocks()
	drawRows()
	drawMain()
end

local function openPass()
	shopGui.OpenAt:Fire("Passes", "DJ")
end

local function read()
	local encoded = remote:GetAttribute("State")
	if type(encoded) == "string" then
		local wasPlaying = isMe(state.dj)
		state = HttpService:JSONDecode(encoded)
		if isMe(state.dj) and not wasPlaying then
			music.Hide:Fire()
		end
		draw()
	end
end

mainButton.Activated:Connect(function()
	if not mayDJ() then
		openPass()
	elseif benchedFor() > 0 then
		return
	elseif isMe(state.dj) then
		remote:FireServer("Stop")
	elseif isMe(state.called) or myPlace() then
		remote:FireServer("Leave")
	else
		remote:FireServer("Join")
	end
end)
card:WaitForChild("Skip").Activated:Connect(function()
	remote:FireServer("Leave")
end)
player:GetAttributeChangedSignal("DJ"):Connect(draw)
player:GetAttributeChangedSignal("DJBenchedUntil"):Connect(draw)
ad.Picture.Image = Passes.DJ.Icon
ad.Title.Text = string.format(Config.PassTitle, Passes.DJ.Name)
ad.About.Text = Passes.DJ.About
remote:GetAttributeChangedSignal("State"):Connect(read)
read()

while true do
	task.wait(DRAW_SECONDS)
	if state.setEnds or state.called then
		drawClocks()
	end
	if player:GetAttribute("DJBenchedUntil") then
		drawMain()
	end
end

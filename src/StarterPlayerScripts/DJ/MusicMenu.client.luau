local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).Menu
local LiveDeck = require(ReplicatedStorage:WaitForChild("DJ"):WaitForChild("LiveDeck"))
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))
local TrackNames = require(ReplicatedStorage:WaitForChild("DJ"):WaitForChild("TrackNames"))

local player = Players.LocalPlayer
local gui = player:WaitForChild("PlayerGui"):WaitForChild("Music")
local openButton = gui:WaitForChild("Open")
local panel = gui:WaitForChild("Panel")
local now = panel:WaitForChild("Now")
local line = panel:WaitForChild("Line")
local empty = panel:WaitForChild("Empty")
local toggle = gui:WaitForChild("MusicControls"):WaitForChild("Toggle")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local audioFolder = Workspace:WaitForChild("DJAudio")
local deckPlayers = {
	audioFolder:WaitForChild("Deck1_Player") :: AudioPlayer,
	audioFolder:WaitForChild("Deck2_Player") :: AudioPlayer,
}

local open = false
local liveDeck = 1
local trackName: string? = nil
local sinceDraw = 0

local function clock(seconds: number): string
	local whole = math.floor(seconds)
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local function drawNow()
	local title, artist = TrackNames.split(trackName or "")
	local deckPlayer = deckPlayers[liveDeck]
	local length = deckPlayer.TimeLength
	local position = math.clamp(deckPlayer.TimePosition, 0, length)
	now.Title.Text = title
	now.About.Text = artist
	now.Track.Fill.Size = UDim2.fromScale(if length > 0 then position / length else 0, 1)
	now.Time.Text = `{clock(position)} / {clock(length)}`
end

local function drawEmpty()
	empty.Visible = line:FindFirstChildWhichIsA("GuiObject") == nil
end

local function setOpen(value: boolean)
	open = value and MenuKit.isReady()
	gui:SetAttribute("Open", open)
	panel.Visible = open
	local selected = GuiService.SelectedObject
	if open then
		drawNow()
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = panel.Main
		end
	elseif selected and selected:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end

local function close()
	setOpen(false)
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
gui:WaitForChild("Show").Event:Connect(function()
	setOpen(true)
end)
gui:WaitForChild("Hide").Event:Connect(close)
remotes:WaitForChild("DJ_StateSync").OnClientEvent:Connect(function(state)
	if type(state) == "table" then
		liveDeck = LiveDeck.pick(state, liveDeck)
		trackName = (if liveDeck == 1 then state.deck1 else state.deck2).trackName
	end
end)

RunService.PreRender:Connect(function(dt)
	local ready = MenuKit.isReady()
	openButton.Visible = ready
	if not open then
		return
	elseif not ready then
		close()
		return
	end
	sinceDraw += dt
	if sinceDraw >= Config.DrawSeconds then
		sinceDraw = 0
		drawNow()
	end
end)

line.ChildAdded:Connect(drawEmpty)
line.ChildRemoved:Connect(drawEmpty)
drawEmpty()
MenuKit.closeForOthers(gui, close)
MenuKit.dock(openButton)
MenuKit.fitScreen(gui, panel)

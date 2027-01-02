local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).NowPlaying
local ClubAccent = require(ReplicatedStorage:WaitForChild("Lighting"):WaitForChild("ClubAccent"))
local LiveDeck = require(ReplicatedStorage:WaitForChild("DJ"):WaitForChild("LiveDeck"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))
local SongWave = require(ReplicatedStorage:WaitForChild("DJ"):WaitForChild("SongWave"))
local TrackNames = require(ReplicatedStorage:WaitForChild("DJ"):WaitForChild("TrackNames"))
local Waveforms = require(ReplicatedStorage:WaitForChild("DJ"):WaitForChild("Waveforms"))

local HEADSHOT = "rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"
local CARD_GAP = 8
local SCALE_STEP = 0.01
local TEXT_FADE = TweenInfo.new(Config.TextFadeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local stateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_StateSync")
local audioFolder = Workspace:WaitForChild("DJAudio")
local deckPlayers = {
	audioFolder:WaitForChild("Deck1_Player") :: AudioPlayer,
	audioFolder:WaitForChild("Deck2_Player") :: AudioPlayer,
}

local gui = script.Parent
local card = gui:WaitForChild("Card")
local scale = card:WaitForChild("UIScale")
local inviteButton = gui.Parent:WaitForChild("InviteGui"):WaitForChild("Open")
local djBlock = card:WaitForChild("DJ")
local divider = card:WaitForChild("Divider")
local headshot = djBlock:WaitForChild("Headshot")
local nameLabel = djBlock:WaitForChild("DJName")
local song = card:WaitForChild("Song")
local track = song:WaitForChild("Track")
local titleLabel = track:WaitForChild("Title")
local artistLabel = track:WaitForChild("Artist")

local wave = SongWave.new(song:WaitForChild("Wave"))

local accent = ClubAccent.get()
local liveDeck = 1
local shownDJ: string? = nil
local shownTrack: string? = nil

local function showDJ(djName: string?)
	if djName == shownDJ then
		return
	end
	shownDJ = djName
	local player = if djName then Players:FindFirstChild(djName) else nil
	if player and player:IsA("Player") then
		nameLabel.Text = player.DisplayName
		headshot.Image = string.format(HEADSHOT, player.UserId)
	end
	djBlock.Visible = player ~= nil
	divider.Visible = player ~= nil
end

local function showTrack(trackName: string?)
	if trackName == shownTrack then
		return
	end
	shownTrack = trackName
	card.Visible = trackName ~= nil
	if not trackName then
		return
	end
	local title, artist = TrackNames.split(trackName)
	titleLabel.Text = title
	artistLabel.Text = artist
	for _, label in { titleLabel, artistLabel } do
		label.TextTransparency = 1
		TweenService:Create(label, TEXT_FADE, { TextTransparency = 0 }):Play()
	end
end

local function placeCard()
	local fullScale = if GuiService.ViewportDisplaySize == Enum.DisplaySize.Small then Config.SmallScreenScale else 1
	local free = GuiService.TopbarInset
	local middle = Headset.room(gui).X / 2
	local rightEdge = math.min(free.Max.X, inviteButton.AbsolutePosition.X)
	local width = card.AbsoluteSize.X / scale.Scale
	local fitScale = (rightEdge - free.Min.X - CARD_GAP * 2) / math.max(width, 1)
	local fits = fitScale >= Config.LeastScale
	local wanted = if fits then math.min(fullScale, fitScale) else fullScale
	if math.abs(wanted - scale.Scale) >= SCALE_STEP then
		scale.Scale = wanted
	end
	local half = width * scale.Scale / 2 + CARD_GAP
	local first = free.Min.X + half
	local last = math.max(first, rightEdge - half)
	local center = if fits then math.clamp(middle, first, last) else middle
	card.Position = UDim2.fromOffset(center, CARD_GAP + if fits then 0 else free.Max.Y)
end

stateSync.OnClientEvent:Connect(function(state)
	if type(state) ~= "table" then
		return
	end
	liveDeck = LiveDeck.pick(state, liveDeck)
	local deckState = if liveDeck == 1 then state.deck1 else state.deck2
	showDJ(if state.autoDJ then nil else state.djName)
	showTrack(deckState.trackName)
	for index, deckPlayer in deckPlayers do
		local assetId = deckPlayer.AssetId
		if assetId ~= "" and not SongWave.isSaved(assetId) and not Waveforms.get(assetId) then
			Waveforms.request(
				assetId,
				if index == liveDeck then Waveforms.DeckPriority else Waveforms.LibraryPriority,
				deckPlayer.TimePosition
			)
		end
	end
end)

ClubAccent.listen(function(color)
	accent = color
end)

local sinceDraw = 0
RunService.RenderStepped:Connect(function(dt)
	sinceDraw += dt
	if sinceDraw >= Config.DrawInterval then
		wave:draw(deckPlayers[liveDeck], accent)
		sinceDraw = 0
	end
end)

PlayerSettings.observe("SongBanner", function()
	gui.Enabled = PlayerSettings.get("SongBanner")
end)

placeCard()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeCard)
card:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeCard)
inviteButton:GetPropertyChangedSignal("AbsolutePosition"):Connect(placeCard)
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(placeCard)
GuiService:GetPropertyChangedSignal("ViewportDisplaySize"):Connect(placeCard)

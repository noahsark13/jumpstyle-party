local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BoothTheme = require(script.Parent:WaitForChild("BoothTheme"))
local ClubAccent = require(ReplicatedStorage:WaitForChild("Lighting"):WaitForChild("ClubAccent"))
local ScrollWave = require(ReplicatedStorage:WaitForChild("DJ"):WaitForChild("ScrollWave"))
local Waveforms = require(ReplicatedStorage:WaitForChild("DJ"):WaitForChild("Waveforms"))

local gui = script.Parent
local window = gui:WaitForChild("SimpleWindow")
local frame = window:WaitForChild("NowPlaying"):WaitForChild("Waveform")
local loading = frame:WaitForChild("Loading")
local fallback = frame:WaitForChild("FallbackFill")
local stateSync = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_StateSync")
local audioFolder = Workspace:WaitForChild("DJAudio")
local deckPlayers = {
	audioFolder:WaitForChild("Deck1_Player") :: AudioPlayer,
	audioFolder:WaitForChild("Deck2_Player") :: AudioPlayer,
}

local imageSize = frame:GetAttribute("ImageSize")
local wave = ScrollWave.new(frame:WaitForChild("WaveImage"), imageSize.X, imageSize.Y, frame.BackgroundColor3)
local deck = 1
local requested: string? = nil
local drawn = { version = nil :: number?, accent = nil :: Color3?, time = 0 }

fallback.Visible = wave == nil
BoothTheme.accent(fallback, "BackgroundColor3")

local function showLoading(entry)
	local text = ""
	if wave and (entry == nil or entry.loadedCount == 0) then
		text = if entry and entry.failed then "no waveform" else "loading waveform…"
	end
	if loading.Text ~= text then
		loading.Text = text
	end
end

local function draw()
	local deckPlayer = deckPlayers[deck]
	local assetId = deckPlayer.AssetId
	local time, duration = deckPlayer.TimePosition, deckPlayer.TimeLength
	if not wave then
		fallback.Size = UDim2.fromScale(if duration > 0 then math.clamp(time / duration, 0, 1) else 0, 1)
		return
	end
	if assetId ~= "" and assetId ~= requested then
		requested = assetId
		drawn.version = nil
		Waveforms.request(assetId, Waveforms.DeckPriority, time)
	end
	local entry = Waveforms.get(assetId)
	showLoading(entry)
	if not entry or duration <= 0 then
		return
	end
	local accent = ClubAccent.get()
	local pixelSeconds = ScrollWave.WindowSeconds / imageSize.X
	if entry.version ~= drawn.version or accent ~= drawn.accent or math.abs(time - drawn.time) >= pixelSeconds / 2 then
		drawn.version, drawn.accent, drawn.time = entry.version, accent, time
		wave:draw(entry, duration, time, accent, BoothTheme.Colors.Wave)
	end
end

stateSync.OnClientEvent:Connect(function(packet)
	if packet.simple and packet.simple.deck ~= deck then
		deck = packet.simple.deck
		drawn.version = nil
	end
end)

RunService.PreRender:Connect(function()
	if gui.Enabled and window.Visible then
		draw()
	end
end)

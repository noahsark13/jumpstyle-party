local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))
local Money = require(ReplicatedStorage:WaitForChild("Cash"):WaitForChild("Money"))
local MusicConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ"))
local RobuxPrices = require(script.Parent.Parent.Shop:WaitForChild("RobuxPrices"))
local TrackNames = require(ReplicatedStorage:WaitForChild("DJ"):WaitForChild("TrackNames"))

local Config = MusicConfig.Requests
local Suggestions = MusicConfig.Suggestions
local ROW = "SongRow"
local FIRST_ORDER = 100
local HEADSHOT = "rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"
local CASH_TAB = "Cash"
local CASH_COLOR = Color3.fromRGB(132, 230, 166)
local CASH_FADE = 0.86
local NARROW = UDim2.new(1, -200, 0, 0)
local WIDE = UDim2.new(1, -120, 0, 0)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("Music")
local panel = gui:WaitForChild("Panel")
local songs = panel:WaitForChild("Songs")
local line = panel:WaitForChild("Line")
local templates = gui:WaitForChild("Templates")
local shopGui = playerGui:WaitForChild("ShopMenu")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local remote = remotes:WaitForChild("DJ_Requests") :: RemoteEvent
local suggestRemote = remotes:WaitForChild("DJ_Suggest") :: RemoteEvent
local stateSync = remotes:WaitForChild("DJ_StateSync")

local state = { open = false, line = {} }
local suggested = { list = {} }
local suggestedAt = -math.huge
local titles: { [number]: string } = {}
local artists: { [number]: string } = {}
local buttons: { [number]: TextButton } = {}
local buyButtons: { [number]: TextButton } = {}

local function balance(): number
	return player:GetAttribute("Cash") or 0
end

local function waitingSongs(): ({ [number]: boolean }, number)
	local taken, mine = {}, 0
	for _, request in state.line do
		taken[request.index] = true
		if request.id == player.UserId then
			mine += 1
		end
	end
	return taken, mine
end

local function drawBuy(index: number, price: number?)
	local buy = buyButtons[index]
	local row = buy.Parent
	local width = if price then NARROW else WIDE
	buy.Visible = price ~= nil
	row.Title.Size = width + UDim2.fromOffset(0, row.Title.Size.Y.Offset)
	row.Artist.Size = width + UDim2.fromOffset(0, row.Artist.Size.Y.Offset)
	if price then
		MenuKit.setButton(buy, RobuxPrices.format(price), true)
	end
end

local function drawSuggestButtons()
	local mine, count = {}, 0
	for _, suggestion in suggested.list do
		if table.find(suggestion.by, player.UserId) then
			mine[suggestion.index] = true
			count += 1
		end
	end
	local mayAsk = count < Suggestions.MostEach and os.clock() - suggestedAt >= Suggestions.GapSeconds
	for index, button in buttons do
		local isPlaying = index == suggested.playing
		local canAsk = mayAsk and not isPlaying and not mine[index]
		local text = if isPlaying
			then Config.PlayingText
			elseif mine[index] then Suggestions.AskedText
			else Suggestions.AskText
		button.Visible = gui:GetAttribute("IsDJ") ~= true
		button.Interactable = canAsk
		MenuKit.setButton(button, text, canAsk)
		drawBuy(index, nil)
	end
end

local function drawButtons()
	if not state.open then
		drawSuggestButtons()
		return
	end
	local taken, mine = waitingSongs()
	local robux = RobuxPrices.product(Config.Product)
	for index, button in buttons do
		local text = Money.format(Config.Price)
		local canAsk = false
		if index == state.playing then
			text = Config.PlayingText
		elseif taken[index] then
			text = Config.WaitingText
		elseif state.djNext then
			text = Config.DJNextText
		elseif #state.line >= Config.MostWaiting then
			text = Config.FullText
		elseif mine >= Config.MostEach then
			text = string.format(Config.YourLimitText, Config.MostEach)
		else
			canAsk = true
		end
		button.Visible = true
		button.Interactable = canAsk
		MenuKit.setButton(button, text, canAsk and balance() >= Config.Price)
		if canAsk and robux then
			button.Fill.BackgroundTransparency = CASH_FADE
			button.Label.TextColor3 = CASH_COLOR
		end
		drawBuy(index, if canAsk then robux else nil)
	end
end

local function drawLine()
	MenuKit.clearRows(line, ROW)
	if gui:GetAttribute("HasDJ") then
		return
	end
	for place, request in state.line do
		local row = templates.Request:Clone()
		row.Name = ROW
		row.LayoutOrder = FIRST_ORDER + place
		row.Picture.Image = string.format(HEADSHOT, request.id)
		row.Title.Text = titles[request.index] or ""
		row.Artist.Text = artists[request.index] or ""
		row.Visible = true
		row.Parent = line
	end
end

local function draw()
	drawButtons()
	drawLine()
end

local function suggest(index: number)
	suggestedAt = os.clock()
	suggestRemote:FireServer(index)
	drawButtons()
	task.delay(Suggestions.GapSeconds, drawButtons)
end

local function ask(index: number)
	if not state.open then
		suggest(index)
		return
	end
	if balance() < Config.Price then
		shopGui.OpenAt:Fire(CASH_TAB)
		return
	end
	remote:FireServer(index)
end

local function readLibrary()
	local encoded = stateSync:GetAttribute("Library")
	if type(encoded) ~= "string" then
		return
	end
	for _, button in buttons do
		button.Parent:Destroy()
	end
	titles, artists, buttons, buyButtons = {}, {}, {}, {}
	for index, track in HttpService:JSONDecode(encoded) do
		local title, artist = TrackNames.split(track.name or "")
		local row = templates.Song:Clone()
		row.Name = title
		row.Title.Text = title
		row.Artist.Text = artist
		row.Visible = true
		row.Parent = songs
		titles[index] = title
		artists[index] = artist
		buttons[index] = row.Ask
		buyButtons[index] = row.Buy
		row.Ask.Activated:Connect(function()
			ask(index)
		end)
		row.Buy.Activated:Connect(function()
			remote:FireServer(index, true)
		end)
	end
	draw()
end

local function readState()
	local encoded = remote:GetAttribute("State")
	if type(encoded) == "string" then
		state = HttpService:JSONDecode(encoded)
		draw()
	end
end

local function readSuggested()
	local encoded = suggestRemote:GetAttribute("State")
	if type(encoded) == "string" then
		suggested = HttpService:JSONDecode(encoded)
		drawButtons()
	end
end

player:GetAttributeChangedSignal("Cash"):Connect(drawButtons)
stateSync:GetAttributeChangedSignal("Library"):Connect(readLibrary)
remote:GetAttributeChangedSignal("State"):Connect(readState)
suggestRemote:GetAttributeChangedSignal("State"):Connect(readSuggested)
gui:GetAttributeChangedSignal("HasDJ"):Connect(draw)
gui:GetAttributeChangedSignal("IsDJ"):Connect(drawButtons)
RobuxPrices.watch(drawButtons)
readSuggested()
readState()
readLibrary()

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DJConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ"))
local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))

local Config = DJConfig.Vote

local DRAW_SECONDS = 0.2

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("DJQueue")
local queueCard = gui:WaitForChild("Card")
local card = gui:WaitForChild("Vote")
local about = card:WaitForChild("About")
local notice = gui:WaitForChild("VotedOff")
local music = playerGui:WaitForChild("Music")
local startButton = music:WaitForChild("Panel"):WaitForChild("VoteOff")
local banner = playerGui:WaitForChild("DJBanner")
local bannerCard = banner:WaitForChild("Card")
local barBody = banner:WaitForChild("Back"):WaitForChild("Body")
local barButton = barBody:WaitForChild("VoteOff")
local barVote = barBody:WaitForChild("Vote")
local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_Queue") :: RemoteEvent

local cardPlace = card.Position
local state = { safeUntil = 0 }
local choice: boolean? = nil
local shownEnds: number? = nil
local wasDJ = false
local noticeEnds = 0

local function canStart(): boolean
	return not state.open
		and Workspace:GetServerTimeNow() >= state.safeUntil
		and #Players:GetPlayers() > Config.LeastVotes
end

local function draw()
	local open = state.open
	local isMine = open ~= nil and open.id == player.UserId
	local mayVote = open ~= nil and not isMine
	card.Visible = mayVote and not (banner.Enabled and bannerCard.Visible)
	card.Position = if queueCard.Visible then cardPlace + UDim2.fromOffset(0, Config.UnderCard) else cardPlace
	notice.Visible = os.clock() < noticeEnds
	startButton.Visible = music:GetAttribute("HasDJ") == true and music:GetAttribute("IsDJ") ~= true
	barButton.Visible = startButton.Visible and not open
	for _, button in { startButton, barButton } do
		MenuKit.setButton(button, Config.StartText, canStart())
	end
	if open and mayVote then
		local left = math.max(0, math.ceil(open.ends - Workspace:GetServerTimeNow()))
		card.Title.Text = string.format(Config.Title, open.name)
		about.Text = string.format(Config.LeftText, left)
		barVote.Title.Text = card.Title.Text
		barVote.Time.Text = string.format(DJConfig.BarVotes.TimeText, left)
		for _, holder in { card, barVote } do
			MenuKit.setButton(holder.Off, string.format(Config.OffText, open.off), choice ~= false)
			MenuKit.setButton(holder.Keep, string.format(Config.KeepText, open.keep), choice ~= true)
		end
	end
	barVote.Visible = mayVote
	barVote:SetAttribute("Waiting", mayVote and choice == nil)
end

local function read()
	local encoded = remote:GetAttribute("Vote")
	if type(encoded) ~= "string" then
		return
	end
	state = HttpService:JSONDecode(encoded)
	local ends = if state.open then state.open.ends else nil
	if ends ~= shownEnds then
		shownEnds = ends
		if not ends then
			choice = nil
		end
	end
	draw()
end

local function choose(wantsOff: boolean)
	choice = wantsOff
	remote:FireServer(if wantsOff then "VoteOff" else "VoteKeep")
	draw()
end

for _, button in { startButton, barButton } do
	button.Activated:Connect(function()
		if canStart() then
			choice = true
			remote:FireServer("StartVote")
		end
	end)
end
for _, holder in { card, barVote } do
	holder:WaitForChild("Off").Activated:Connect(function()
		choose(true)
	end)
	holder:WaitForChild("Keep").Activated:Connect(function()
		choose(false)
	end)
end
music:GetAttributeChangedSignal("IsDJ"):Connect(function()
	wasDJ = music:GetAttribute("IsDJ") == true
	draw()
end)
music:GetAttributeChangedSignal("HasDJ"):Connect(draw)
player:GetAttributeChangedSignal("DJBenchedUntil"):Connect(function()
	if wasDJ then
		noticeEnds = os.clock() + Config.NoticeSeconds
		draw()
	end
end)
remote:GetAttributeChangedSignal("Vote"):Connect(read)
wasDJ = music:GetAttribute("IsDJ") == true
read()

while true do
	task.wait(DRAW_SECONDS)
	draw()
end

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MenuKit = require(script.Parent.Parent:WaitForChild("Shop"):WaitForChild("MenuKit"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DJ")).Skip

local ATTRIBUTE = "Skip"

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local music = playerGui:WaitForChild("Music")
local buttons = {
	music:WaitForChild("Panel"):WaitForChild("Skip"),
	playerGui:WaitForChild("DJBanner"):WaitForChild("Back"):WaitForChild("Body"):WaitForChild("Skip"),
}
local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DJ_Queue") :: RemoteEvent

local state = { open = false, request = false, need = 1, by = {} }

local function canVote(): boolean
	return state.open and not table.find(state.by, player.UserId)
end

local function draw()
	for _, button in buttons do
		button.Visible = not state.request and music:GetAttribute("HasDJ") ~= true
		MenuKit.setButton(button, string.format(Config.Text, #state.by, state.need), canVote())
	end
end

local function read()
	local encoded = remote:GetAttribute(ATTRIBUTE)
	if type(encoded) == "string" then
		state = HttpService:JSONDecode(encoded)
	end
	draw()
end

for _, button in buttons do
	button.Activated:Connect(function()
		if canVote() then
			remote:FireServer("Skip")
		end
	end)
end
remote:GetAttributeChangedSignal(ATTRIBUTE):Connect(read)
music:GetAttributeChangedSignal("HasDJ"):Connect(draw)
read()

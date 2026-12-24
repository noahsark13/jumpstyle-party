local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local BeatHit = require(script.Parent.BeatHit)
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Dances"))
local Dancer = require(script.Parent.Dancer)

local IDLE = Color3.fromRGB(13, 13, 16)
local CHOSEN = Color3.fromRGB(88, 70, 190)
local BOTTOM_GAP = 18
local BOTTLES_ROW = 52

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("DanceMenu")
local button = gui:WaitForChild("Sync")
local action = gui:WaitForChild("DanceControls"):WaitForChild("Sync")
local barHud = playerGui:WaitForChild("BarHud")

local slotById: { [string]: number } = {}
for index, slot in Config.Slots do
	slotById[tostring(slot.Id)] = index
end

local offered: Player? = nil
local leader: Player? = nil
local leaderSeen = 0
local following = false
local copied: number? = nil

local function humanoidOf(who: Player): Humanoid?
	local character = who.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function danceOf(who: Player): (number?, AnimationTrack?)
	local humanoid = humanoidOf(who)
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil, nil
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		local animation = track.Animation
		local id = animation and string.match(animation.AnimationId, "%d+")
		local index = id and slotById[id]
		if index and track.IsPlaying then
			return index, track
		end
	end
	return nil, nil
end

local function distanceTo(who: Player): number
	local mine, theirs = player.Character, who.Character
	if not mine or not theirs then
		return math.huge
	end
	return (mine:GetPivot().Position - theirs:GetPivot().Position).Magnitude
end

local function lookAround(): Player?
	local best, bestDistance = nil, Config.Sync.Range
	for _, other in Players:GetPlayers() do
		local distance = if other == player then math.huge else distanceTo(other)
		if distance < Config.Sync.KeepRange then
			local index, track = danceOf(other)
			if index and track then
				Dancer.align(track, index)
				BeatHit.mark(other.Character)
				if distance < bestDistance then
					best, bestDistance = other, distance
				end
			end
		end
	end
	return best
end

local function draw()
	local humanoid = humanoidOf(player)
	local shown = leader or offered
	button.Visible = shown ~= nil and humanoid ~= nil and Dancer.canDance(humanoid)
	if shown then
		local text = if leader then Config.Sync.SyncedText else Config.Sync.OfferText
		button.Text = string.format(text, shown.DisplayName)
	end
	button.BackgroundColor3 = if leader then CHOSEN else IDLE
	button.Position = UDim2.new(0.5, 0, 1, -((barHud:GetAttribute("StackTop") or BOTTOM_GAP) + BOTTLES_ROW))
end

local function release()
	leader = nil
	Dancer.unfollow()
	draw()
end

local function copy(who: Player): boolean
	local index, track = danceOf(who)
	if not index or not track then
		return false
	end
	following = true
	copied = index
	Dancer.follow(index, track)
	following = false
	return Dancer.current() == index
end

local function toggle()
	if UserInputService:GetFocusedTextBox() or not button.Visible then
		return
	end
	if leader then
		release()
		return
	end
	local target = offered
	if target and copy(target) then
		leader = target
		leaderSeen = os.clock()
		draw()
	end
end

local function keepFollowing(who: Player)
	if copy(who) then
		leaderSeen = os.clock()
	end
	local gone = not who.Parent or distanceTo(who) > Config.Sync.KeepRange
	if gone or os.clock() - leaderSeen > Config.Sync.LeaderStoppedSeconds then
		release()
	end
end

local function check()
	if leader then
		keepFollowing(leader)
	end
	if Dancer.current() and player.Character then
		BeatHit.mark(player.Character)
	end
	local nearest = lookAround()
	offered = if leader then nil else nearest
	draw()
end

action.Pressed:Connect(toggle)
Dancer.Changed:Connect(function()
	if leader and not following and Dancer.current() ~= copied then
		release()
	end
end)

while true do
	check()
	task.wait(Config.Sync.CheckEverySeconds)
end

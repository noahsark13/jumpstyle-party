local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TextService = game:GetService("TextService")

local AutoDJ = require(script.Parent.AutoDJ)
local Cash = require(ServerScriptService.Cash.Cash)
local Config = require(ReplicatedStorage.Config.DJ)
local CrateStore = require(script.Parent.CrateStore)
local DJMic = require(script.Parent.DJMic)
local DJQueue = require(script.Parent.DJQueue)
local DJSystem = require(script.Parent.DJSystem)
local DJVote = require(script.Parent.DJVote)
local DebugConfig = require(ReplicatedStorage.Config.Debug)
local LiveDeck = require(ReplicatedStorage.DJ.LiveDeck)
local Mover = require(ServerScriptService.Admin.Mover)
local Passes = require(ReplicatedStorage.Config.Passes)
local Profiles = require(ServerScriptService.Profiles.Profiles)
local Purchases = require(ServerScriptService.Shop.Purchases)
local SimpleDJ = require(script.Parent.SimpleDJ)
local SkipVote = require(script.Parent.SkipVote)
local SongRequests = require(script.Parent.SongRequests)
local SongSuggestions = require(script.Parent.SongSuggestions)

local FLAT = Vector3.new(1, 0, 1)
local STATE_SYNC_INTERVAL_SECONDS = 0.1

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local actionRemote = remotes:WaitForChild("DJ_Action")
local stateSyncRemote = remotes:WaitForChild("DJ_StateSync")
local cratesRemote = remotes:WaitForChild("DJ_Crates")
local queueRemote = remotes:WaitForChild("DJ_Queue")
local requestsRemote = remotes:WaitForChild("DJ_Requests")
local suggestRemote = remotes:WaitForChild("DJ_Suggest")
local boothPart = workspace:WaitForChild("DJBooth"):WaitForChild("BoothPart")
local stageCenter, stageSize = workspace.Club.Stage:WaitForChild("StageWalls"):GetBoundingBox()

local currentDJ: Player? = nil
local awaySince: number? = nil
local simple = false
local liveDeck = 1
local groupRanks: { [Player]: number } = {}
local lastCrateRequestAt = {}
local lastMicRequestAt = {}
local lastQueueRequestAt = {}
local lastSongRequestAt = {}
local saveScheduled = {}
local libraryPublished = false

local function log(message: string)
	if DebugConfig.Logging then
		print("[DJ] " .. message)
	end
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isDeck(value: any): boolean
	return value == 1 or value == 2
end

local function isTrackIndex(value: any): boolean
	return isFiniteNumber(value) and DJSystem.Library[value] ~= nil
end

local function passesSpamGuard(times: { [Player]: number }, player: Player, minInterval: number): boolean
	local now = os.clock()
	local previous = times[player]
	if previous and now - previous < minInterval then
		return false
	end
	times[player] = now
	return true
end

local function groupRank(player: Player): number
	local known = groupRanks[player]
	if known then
		return known
	end
	local ok, rank = pcall(function()
		return player:GetRankInGroupAsync(Config.FullDecks.GroupId)
	end)
	if not ok then
		warn("[DJ] Group check failed: " .. tostring(rank))
		return 0
	end
	if player.Parent then
		groupRanks[player] = rank
	end
	return rank
end

local function hasFullDecks(player: Player): boolean
	return Config.FullDecks.Enabled and groupRank(player) >= Config.FullDecks.LeastRank
end

local function mayDJ(player: Player): boolean
	return player:GetAttribute("DJ") == true or (Passes.DJ.PassId == 0 and not RunService:IsStudio())
end

local function publishLibrary()
	local library = {}
	for index, track in DJSystem.Library do
		library[index] = { id = track.id, name = track.name, bpm = track.bpm, key = track.key }
	end
	stateSyncRemote:SetAttribute("Library", HttpService:JSONEncode(library))
end

local function filterCrateName(player: Player, rawName: any): string?
	if type(rawName) ~= "string" then
		return nil
	end
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(rawName, player.UserId, Enum.TextFilterContext.PublicChat)
	end)
	if not ok or not result then
		warn("[DJ] Crate name filter failed: " .. tostring(result))
		return nil
	end
	local ok2, filtered = pcall(function()
		return result:GetNonChatStringForUserAsync(player.UserId)
	end)
	if not ok2 or type(filtered) ~= "string" then
		warn("[DJ] GetNonChatString failed: " .. tostring(filtered))
		return nil
	end
	return filtered
end

local audioFolder = Instance.new("Folder")
audioFolder.Name = "DJAudio"
audioFolder.Parent = workspace
DJSystem.Init(audioFolder)
publishLibrary()
DJQueue.start(queueRemote)
SongRequests.start(requestsRemote)
SongSuggestions.start(suggestRemote)
AutoDJ.WaitingRequest = SongRequests.first
AutoDJ.Start(DJSystem)

local presetCrates = DJSystem.ResolveCrates()

local function pushCrates(player: Player)
	local combined = table.clone(presetCrates)
	for _, crate in DJSystem.ResolveCustomCrates(CrateStore.Get(player.UserId)) do
		table.insert(combined, crate)
	end
	cratesRemote:FireClient(player, combined)
end

local function onPlayerAdded(player: Player)
	task.spawn(groupRank, player)
	DJVote.join(player)
	CrateStore.Load(player.UserId)
	if not player.Parent then
		CrateStore.Unload(player.UserId)
		return
	end
	task.defer(pushCrates, player)
end

local function playingIndex(state): number?
	liveDeck = LiveDeck.pick(state, liveDeck)
	local deck = if liveDeck == 1 then state.deck1 else state.deck2
	if deck.isPlaying then
		for index, track in DJSystem.Library do
			if track.name == deck.trackName then
				return index
			end
		end
	end
	return nil
end

local function isOnStage(player: Player): boolean
	local root = Mover.rootOf(player)
	if not root then
		return false
	end
	local offset = stageCenter:PointToObjectSpace(root.Position):Abs()
	local reach = stageSize / 2
	return offset.X <= reach.X and offset.Y <= reach.Y and offset.Z <= reach.Z
end

local function isClear(spot: Vector3, player: Player): boolean
	for _, other in Players:GetPlayers() do
		local root = if other == player then nil else Mover.rootOf(other)
		if root and ((root.Position - spot) * FLAT).Magnitude < Config.Queue.SpotClearance then
			return false
		end
	end
	return true
end

local function firstClear(offsets: { Vector3 }, player: Player): Vector3
	for _, offset in offsets do
		local spot = boothPart.CFrame:PointToWorldSpace(offset)
		if isClear(spot, player) then
			return spot
		end
	end
	return boothPart.CFrame:PointToWorldSpace(offsets[1])
end

local function sendToDanceFloor(player: Player)
	if isOnStage(player) then
		local spot = firstClear(Config.Queue.LeaveSpots, player)
		Mover.toPlace(player, { at = spot, look = boothPart.Position }, 1)
	end
end

local function releaseBooth(player: Player)
	if currentDJ ~= player then
		return
	end
	currentDJ = nil
	awaySince = nil
	DJMic.set(nil)
	DJSystem.SetBoothHolder(nil, false)
	DJQueue.finish()
	DJVote.setDJ(nil)
	SongSuggestions.clear()
	if player.Parent then
		actionRemote:FireClient(player, { action = "BoothReleased" })
		task.spawn(sendToDanceFloor, player)
	end
	if simple then
		simple = false
		SimpleDJ.Stop()
		log(player.Name .. " released the simple decks.")
		return
	end
	DJSystem.ResetDeck(1)
	DJSystem.ResetDeck(2)
	DJSystem.CancelCrossfade()
	log(player.Name .. " released the booth; resuming AutoDJ.")
	AutoDJ.Resume(DJSystem)
end

local function giveBooth(player: Player)
	local full = hasFullDecks(player)
	local noLimit = not RunService:IsStudio() and groupRank(player) >= Config.Queue.NoLimitRank
	if not DJQueue.isFreeFor(player) or SongRequests.isBusy() or not player.Parent then
		return
	end
	currentDJ = player
	awaySince = nil
	simple = not full
	DJQueue.take(player, noLimit)
	DJVote.setDJ(player)
	DJSystem.SetBoothHolder(player, full)
	if full then
		AutoDJ.Stop()
	end
	actionRemote:FireClient(player, { action = "TakeoverGranted", simple = simple })
	pushCrates(player)
	log(player.Name .. " took the booth.")
end

local function bringToBooth(player: Player)
	pcall(function()
		player:RequestStreamAroundAsync(boothPart.Position, Config.Queue.StreamSeconds)
	end)
	if DJQueue.called() ~= player then
		return
	end
	local root = Mover.rootOf(player)
	if not root then
		return
	end
	local spot = firstClear(Config.Queue.StandSpots, player)
	local problem = Mover.toPlace(player, { at = spot, look = spot + boothPart.CFrame.LookVector }, 1)
	if not problem and DJQueue.called() == player then
		giveBooth(player)
	end
end

local bringing = false
local function bringCalled()
	local player = DJQueue.called()
	if not player or bringing or player:GetAttribute("Down") or not Mover.rootOf(player) then
		return
	end
	bringing = true
	task.spawn(function()
		local ok, problem = pcall(bringToBooth, player)
		bringing = false
		if not ok then
			warn("[DJ] Bringing the next DJ failed: " .. tostring(problem))
		end
	end)
end

local function releaseIfGone()
	local dj = currentDJ
	if not dj then
		return
	end
	local character = dj.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		releaseBooth(dj)
		return
	end
	if isOnStage(dj) then
		awaySince = nil
		return
	end
	local now = os.clock()
	local since = awaySince or now
	awaySince = since
	if now - since >= Config.Booth.LeaveGraceSeconds then
		releaseBooth(dj)
	end
end

local function scheduleSave(userId: number)
	if saveScheduled[userId] then
		return
	end
	saveScheduled[userId] = true
	task.delay(Config.Crates.SaveDelaySeconds, function()
		saveScheduled[userId] = nil
		if CrateStore.IsDirty(userId) then
			CrateStore.Save(userId)
		end
	end)
end

local freshTrack: { [number]: boolean } = {}

local deckActions = {
	Play = function(deck)
		DJSystem.Play(deck)
		if currentDJ and freshTrack[deck] then
			freshTrack[deck] = nil
			Profiles.add(currentDJ, "Songs", 1)
		end
	end,
	Pause = function(deck)
		DJSystem.Pause(deck)
	end,
	LoadTrack = function(deck, args)
		if isTrackIndex(args.trackIndex) then
			DJSystem.LoadTrack(deck, DJSystem.Library[args.trackIndex])
			freshTrack[deck] = true
		end
	end,
	SetEQ = function(deck, args)
		if isFiniteNumber(args.low) and isFiniteNumber(args.mid) and isFiniteNumber(args.high) then
			DJSystem.SetEQ(deck, args.low, args.mid, args.high)
		end
	end,
	ToggleKillLow = function(deck)
		DJSystem.ToggleKillLow(deck)
	end,
	ToggleKillMid = function(deck)
		DJSystem.ToggleKillMid(deck)
	end,
	ToggleKillHigh = function(deck)
		DJSystem.ToggleKillHigh(deck)
	end,
	FlatEQ = function(deck)
		DJSystem.FlatEQ(deck)
	end,
	SetBeatLoop = function(deck, args)
		if table.find(Config.Deck.LoopBeatOptions, args.beats) then
			DJSystem.SetBeatLoop(deck, args.beats)
		end
	end,
	ClearLoop = function(deck)
		DJSystem.ClearLoop(deck)
	end,
	ToggleReverb = function(deck)
		DJSystem.ToggleReverb(deck)
	end,
	ToggleEcho = function(deck)
		DJSystem.ToggleEcho(deck)
	end,
	ToggleDistortion = function(deck)
		DJSystem.ToggleDistortion(deck)
	end,
	SeekTo = function(deck, args)
		if isFiniteNumber(args.time) then
			DJSystem.SeekTo(deck, args.time)
		end
	end,
	SetDeckVolume = function(deck, args)
		if isFiniteNumber(args.volume) then
			DJSystem.SetDeckVolume(deck, args.volume)
		end
	end,
	SetTempo = function(deck, args)
		if isFiniteNumber(args.tempo) then
			DJSystem.SetTempo(deck, args.tempo)
		end
	end,
	ToggleSync = function(deck)
		DJSystem.ToggleSync(deck)
	end,
	Nudge = function(deck, args)
		if isFiniteNumber(args.direction) then
			DJSystem.Nudge(deck, args.direction)
		end
	end,
	SetFilter = function(deck, args)
		if isFiniteNumber(args.value) then
			DJSystem.SetFilter(deck, args.value)
		end
	end,
}

local mixerActions = {
	SetCrossfader = function(args)
		if isFiniteNumber(args.position) then
			DJSystem.CancelCrossfade()
			DJSystem.SetCrossfader(args.position)
		end
	end,
	CrossfadeOver = function(args)
		if
			isFiniteNumber(args.beats)
			and args.beats > 0
			and args.beats <= Config.Deck.MaxCrossfadeBeats
			and isDeck(args.fromDeck)
		then
			DJSystem.CrossfadeOver(args.beats, args.fromDeck)
		end
	end,
	CancelCrossfade = function()
		DJSystem.CancelCrossfade()
	end,
}

local crateActions = {
	CreateCrate = function(player, args)
		local name = filterCrateName(player, args.name)
		return name ~= nil and CrateStore.Create(player.UserId, name)
	end,
	DeleteCrate = function(player, args)
		return type(args.name) == "string" and CrateStore.Delete(player.UserId, args.name)
	end,
	AddToCrate = function(player, args)
		return isTrackIndex(args.trackIndex)
			and type(args.crate) == "string"
			and CrateStore.AddTrack(player.UserId, args.crate, DJSystem.Library[args.trackIndex].id)
	end,
	RemoveFromCrate = function(player, args)
		return isTrackIndex(args.trackIndex)
			and type(args.crate) == "string"
			and CrateStore.RemoveTrack(player.UserId, args.crate, DJSystem.Library[args.trackIndex].id)
	end,
	ReorderCrate = function(player, args)
		return isTrackIndex(args.trackIndex)
			and type(args.crate) == "string"
			and isFiniteNumber(args.targetPos)
			and CrateStore.MoveTrack(player.UserId, args.crate, DJSystem.Library[args.trackIndex].id, args.targetPos)
	end,
}

AutoDJ.OnPickPlayed = function(player, index)
	if not SongRequests.started(index) and player.Parent then
		Profiles.add(player, "Songs", 1)
	end
end

DJVote.start(queueRemote, releaseBooth)
SkipVote.start(queueRemote)

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	DJQueue.leave(player)
	releaseBooth(player)
	SongSuggestions.leave(player)
	DJVote.leave(player)
	SkipVote.leave(player)
	lastCrateRequestAt[player] = nil
	lastMicRequestAt[player] = nil
	lastQueueRequestAt[player] = nil
	lastSongRequestAt[player] = nil
	groupRanks[player] = nil
	CrateStore.Unload(player.UserId)
end)

game:BindToClose(function()
	for _, player in Players:GetPlayers() do
		CrateStore.Unload(player.UserId)
	end
end)

queueRemote.OnServerEvent:Connect(function(player: Player, action: any)
	if not passesSpamGuard(lastQueueRequestAt, player, Config.Queue.RequestGapSeconds) then
		return
	end
	if action == "Join" and mayDJ(player) and not DJVote.isBenched(player) then
		DJQueue.join(player, player:GetAttribute("Vip") == true)
	elseif action == "Leave" then
		DJQueue.leave(player)
	elseif action == "Stop" then
		releaseBooth(player)
	elseif action == "Skip" then
		SkipVote.add(player)
	elseif action == "StartVote" then
		DJVote.open(player)
	elseif action == "VoteOff" or action == "VoteKeep" then
		DJVote.choose(player, action == "VoteOff")
	end
end)

local function buyRequest(player: Player, index: number)
	local party = Profiles.partyOf(player)
	if party and SongRequests.mayAdd(player, index) then
		party.wanted[Config.Requests.Product] = DJSystem.Library[index].id
		Purchases.prompt(player, Config.Requests.Product)
	end
end

Purchases.onBought(Config.Requests.Product, function(player: Player): boolean
	local party = Profiles.partyOf(player)
	if not party then
		return false
	end
	local wanted = party.wanted[Config.Requests.Product]
	local index = if wanted then DJSystem.IndexForAsset(wanted) else nil
	if not index then
		return Cash.bought(player, Config.Requests.Price, Config.Requests.Product)
	end
	party.wanted[Config.Requests.Product] = nil
	SongRequests.addPaid(player, index)
	AutoDJ.CueRequest()
	return true
end)

requestsRemote.OnServerEvent:Connect(function(player: Player, index: any, withRobux: any)
	if not isTrackIndex(index) or not passesSpamGuard(lastSongRequestAt, player, Config.Requests.RequestGapSeconds) then
		return
	elseif withRobux == true then
		buyRequest(player, index)
	elseif SongRequests.add(player, index) then
		AutoDJ.CueRequest()
	end
end)

suggestRemote.OnServerEvent:Connect(function(player: Player, index: any)
	if currentDJ and currentDJ ~= player and isTrackIndex(index) then
		SongSuggestions.add(player, index)
	end
end)

local sinceSync = 0
RunService.Heartbeat:Connect(function(dt)
	DJSystem.Tick()
	if DJSystem.NamesResolved and not libraryPublished then
		libraryPublished = true
		publishLibrary()
	end
	sinceSync += dt
	if sinceSync >= STATE_SYNC_INTERVAL_SECONDS then
		if currentDJ then
			Profiles.add(currentDJ, "BoothSeconds", sinceSync)
			if DJSystem.GetState(1).isPlaying or DJSystem.GetState(2).isPlaying then
				Cash.work(currentDJ, "Booth", sinceSync)
			end
		end
		sinceSync = 0
		releaseIfGone()
		DJMic.step()
		if DJQueue.isSetOver() and currentDJ then
			releaseBooth(currentDJ)
		end
		local auto = AutoDJ.GetStatus()
		if SongRequests.update(currentDJ == nil, auto.current, DJQueue.isAnyoneNext()) then
			AutoDJ.CueRequest()
		end
		DJQueue.setHeld(SongRequests.isBusy())
		bringCalled()
		DJVote.step()
		if SkipVote.step(currentDJ == nil and not auto.mixing, auto.current, SongRequests.isPlaying()) then
			AutoDJ.MixNow(Config.Skip.LeastSongSeconds)
		end
		local state = {
			deck1 = DJSystem.GetState(1),
			deck2 = DJSystem.GetState(2),
			xfPos = DJSystem.GetCrossfaderPos(),
			autoDJ = currentDJ == nil,
			djName = if currentDJ then currentDJ.Name else nil,
			simple = if simple then SimpleDJ.GetState() else nil,
		}
		SongSuggestions.played(playingIndex(state))
		stateSyncRemote:FireAllClients(state)
	end
end)

actionRemote.OnServerEvent:Connect(function(player, args)
	if type(args) ~= "table" then
		return
	end
	if args.action == "ReleaseBooth" then
		releaseBooth(player)
		return
	end
	if currentDJ ~= player then
		return
	end
	if args.action == "SetMic" then
		if type(args.on) == "boolean" and passesSpamGuard(lastMicRequestAt, player, Config.Mic.RequestGapSeconds) then
			DJMic.set(if args.on then player else nil)
		end
		return
	end
	if simple then
		SimpleDJ.Handle(player, args)
		return
	end
	local deckAction = deckActions[args.action]
	if deckAction then
		if isDeck(args.deck) then
			deckAction(args.deck, args)
		end
		return
	end
	local mixerAction = mixerActions[args.action]
	if mixerAction then
		mixerAction(args)
	end
end)

cratesRemote.OnServerEvent:Connect(function(player, args)
	if type(args) ~= "table" then
		return
	end
	local crateAction = crateActions[args.action]
	if not crateAction or not passesSpamGuard(lastCrateRequestAt, player, Config.Crates.RequestSpamGuardSeconds) then
		return
	end
	if crateAction(player, args) == true then
		scheduleSave(player.UserId)
		pushCrates(player)
	end
end)

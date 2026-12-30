--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local Body = require(ReplicatedStorage.Config.DrunkBody)
local Carry = require(script.Parent.Carry)
local Config = require(ReplicatedStorage.Config.Drinking)
local DrinkEffects = require(ReplicatedStorage.Bar.DrinkEffects)
local Drinks = require(ReplicatedStorage.Bar.Drinks)
local Profiles = require(ServerScriptService.Profiles.Profiles)
local Ragdoll = require(script.Parent.Ragdoll)

local Drunk = Config.Drunk
local FLAT = Vector3.new(1, 0, 1)

type Mode = "Out" | "Crawl"
type State = {
	level: number,
	pending: number,
	shown: number,
	mode: Mode?,
	modeUntil: number,
	limpUntil: number,
	stumbleAt: number,
	crashUntil: number,
	restAt: number,
	restUntil: number,
	effect: any?,
	effectUntil: number,
	fadeAt: number,
}

local freeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Drunk_Wriggle") :: RemoteEvent

local Drunkenness = {}

local states: { [Player]: State } = {}

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function isSeated(player: Player): boolean
	local humanoid = humanoidOf(player)
	return humanoid ~= nil and humanoid.SeatPart ~= nil
end

local function stageOf(level: number): any
	local current = Drunk.stages[1]
	for _, stage in Drunk.stages do
		if level >= stage.at then
			current = stage
		end
	end
	return current
end

local function crashWalk(state: State): number
	if state.crashUntil == 0 then
		return 1
	end
	local since = Body.Crash.seconds - (state.crashUntil - os.clock())
	local share = math.clamp(since / Body.Crash.slowSeconds, 0, 1)
	return 1 + (Body.Crash.walk - 1) * share
end

local function move(player: Player, state: State)
	local humanoid = humanoidOf(player)
	if not humanoid then
		return
	end
	local effect = state.effect
	local walk = if effect and effect.walk then effect.walk else 1
	local jump = if effect and effect.jump then effect.jump else 1
	if state.mode == "Crawl" and not humanoid.SeatPart then
		humanoid.WalkSpeed = if state.restUntil > 0 then 0 else Body.Crawl.speed
		humanoid.JumpHeight = 0
		return
	end
	local load = if Carry.isCarrying(player) then Body.Carry.walk else 1
	humanoid.WalkSpeed = StarterPlayer.CharacterWalkSpeed * stageOf(state.level).walk * walk * load * crashWalk(state)
	humanoid.JumpHeight = StarterPlayer.CharacterJumpHeight * jump
end

local function publish(player: Player, state: State, force: boolean)
	if force or math.abs(state.level - state.shown) >= Drunk.syncStep or (state.level == 0 and state.shown ~= 0) then
		state.shown = state.level
		player:SetAttribute("Drunk", state.level)
		move(player, state)
	end
end

local function clearEffect(player: Player, state: State)
	state.effect = nil
	player:SetAttribute("DrinkEffect", nil)
	player:SetAttribute("DrinkEffectUntil", nil)
	move(player, state)
end

local function flag(player: Player, name: string, on: boolean)
	player:SetAttribute(name, if on then true else nil)
end

local function setCrash(player: Player, state: State, untilTime: number)
	state.crashUntil = untilTime
	flag(player, "Crashing", untilTime > 0)
end

local function setRest(player: Player, state: State, untilTime: number)
	state.restUntil = untilTime
	flag(player, "Resting", untilTime > 0)
end

local function removePrompt(character: Model)
	local prompt = character:FindFirstChild(Body.Carry.Name, true)
	if prompt then
		prompt:Destroy()
	end
end

local function addPrompt(player: Player, character: Model)
	local torso = character:FindFirstChild("UpperTorso")
	if not torso or torso:FindFirstChild(Body.Carry.Name) then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = Body.Carry.Name
	prompt.ActionText = Body.Carry.PickUpText
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.KeyboardKeyCode = Body.Carry.Key
	prompt.GamepadKeyCode = Body.Carry.Gamepad
	prompt.MaxActivationDistance = Body.Carry.Distance
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function(other)
		if other:GetAttribute("Carrying") == player.UserId then
			Carry.drop(other)
		else
			Carry.pickUp(other, player)
		end
	end)
	prompt.Parent = torso
end

local function pose(player: Player, state: State)
	local character = player.Character
	if not character then
		return
	end
	local mode = state.mode
	local isCrawl = mode == "Crawl" and not isSeated(player)
	local isLimp = mode == "Out" or Carry.isCarried(player) or os.clock() < state.limpUntil
	flag(player, "Down", mode ~= nil)
	flag(player, "PassedOut", mode == "Out")
	if isLimp then
		Ragdoll.start(player, character)
	else
		Ragdoll.stop(character)
		if isCrawl then
			Ragdoll.soften(character)
		else
			Ragdoll.harden(character)
		end
	end
	flag(player, "Crawling", isCrawl and not isLimp)
	flag(player, "Ragdolled", isLimp)
	if mode == "Out" or isCrawl then
		addPrompt(player, character)
	else
		removePrompt(character)
	end
	move(player, state)
end

local function setMode(player: Player, state: State, mode: Mode?, seconds: number)
	setCrash(player, state, 0)
	setRest(player, state, 0)
	state.restAt = 0
	state.mode = mode
	state.modeUntil = os.clock() + seconds
	if mode == nil then
		Carry.drop(player)
		state.limpUntil = 0
	elseif Carry.isCarrying(player) then
		Carry.drop(player)
	end
	pose(player, state)
end

local function stumbleStage(level: number): any
	local current = nil
	for _, stage in Body.Stumble.stages do
		if level >= stage.at then
			current = stage
		end
	end
	return current
end

local function isMoving(player: Player): boolean
	local humanoid = humanoidOf(player)
	local root = humanoid and humanoid.RootPart
	return humanoid ~= nil
		and root ~= nil
		and humanoid.SeatPart == nil
		and not root.Anchored
		and (root.AssemblyLinearVelocity * FLAT).Magnitude >= Body.Stumble.movingSpeed
end

local function wander(player: Player, state: State)
	local stage = stumbleStage(state.level)
	local now = os.clock()
	if not stage then
		state.stumbleAt = 0
		return
	elseif state.stumbleAt == 0 then
		state.stumbleAt = now + stage.least
		return
	elseif now < state.stumbleAt or not isMoving(player) then
		return
	end
	state.stumbleAt = now + stage.least + math.random() * (stage.most - stage.least)
	local side = if math.random() < 0.5 then -1 else 1
	player:SetAttribute("StumbleStrength", stage.strength * side)
	player:SetAttribute("Stumbles", ((player:GetAttribute("Stumbles") :: number?) or 0) + 1)
end

local function pick(range: NumberRange): number
	return range.Min + math.random() * (range.Max - range.Min)
end

local function catchBreath(player: Player, state: State, now: number)
	if state.mode ~= "Crawl" or state.limpUntil > 0 or Carry.isCarried(player) or isSeated(player) then
		if state.restUntil > 0 then
			setRest(player, state, 0)
			move(player, state)
		end
		return
	elseif state.restUntil == 0 and now >= state.restAt then
		setRest(player, state, now + pick(Body.Breather.lasts))
	elseif state.restUntil > 0 and now >= state.restUntil then
		setRest(player, state, 0)
		state.restAt = now + pick(Body.Breather.every)
	else
		return
	end
	move(player, state)
end

local function comeRound(player: Player, state: State, now: number, dt: number)
	local left = state.modeUntil - now
	if state.mode == "Out" then
		left += Body.Crawl.seconds
	end
	local above = math.max(0, state.level - Drunk.wakeLevel)
	state.level -= above * math.min(1, dt / math.max(left, dt))
	publish(player, state, false)
end

local function stepDown(player: Player, state: State, dt: number)
	local now = os.clock()
	if state.mode == "Crawl" and Carry.isCarried(player) then
		state.modeUntil += dt
	else
		comeRound(player, state, now, dt)
	end
	if now >= state.modeUntil then
		if state.mode == "Out" then
			setMode(player, state, "Crawl", Body.Crawl.seconds)
		else
			setMode(player, state, nil, 0)
		end
	elseif state.limpUntil > 0 and now >= state.limpUntil then
		state.limpUntil = 0
		pose(player, state)
	end
	catchBreath(player, state, now)
	local humanoid = humanoidOf(player)
	local character = player.Character
	if humanoid and character and character:FindFirstChildOfClass("Tool") then
		humanoid:UnequipTools()
	end
end

local function leaveSeat(player: Player): boolean
	local humanoid = humanoidOf(player)
	if not humanoid or not humanoid.SeatPart then
		return false
	end
	humanoid.Sit = false
	return true
end

local function step(player: Player, state: State, dt: number, onPassOut: (Player) -> ())
	if state.effect and Workspace:GetServerTimeNow() >= state.effectUntil then
		clearEffect(player, state)
	end
	if state.mode then
		stepDown(player, state, dt)
		return
	end
	if state.pending > 0 then
		local taken = math.min(state.pending, Drunk.absorbPerSecond * dt)
		state.pending -= taken
		state.level = math.min(Drunk.full, state.level + taken)
	elseif state.level > 0 and os.clock() >= state.fadeAt then
		local sober = if state.effect and state.effect.sober then state.effect.sober else 1
		state.level = math.max(0, state.level - Drunk.fadePerSecond * sober * dt)
	end
	publish(player, state, false)
	if state.level >= Drunk.full then
		if state.crashUntil == 0 then
			setCrash(player, state, os.clock() + Body.Crash.seconds)
		end
		if os.clock() < state.crashUntil then
			state.pending = Drunk.syncStep
			move(player, state)
			return
		end
		if leaveSeat(player) then
			state.pending = Drunk.syncStep
			return
		end
		state.pending = 0
		publish(player, state, true)
		onPassOut(player)
		setMode(player, state, "Out", Drunk.outSeconds)
	else
		wander(player, state)
	end
end

function Drunkenness.drink(player: Player, taken: { Drinks.Layer })
	local state = states[player]
	if not state or Drunkenness.isDown(player) or state.crashUntil > 0 then
		return
	end
	local pure = DrinkEffects.strength(taken)
	if pure > 0 then
		state.pending += pure * Drunk.perPureOunce
		state.fadeAt = math.max(state.fadeAt, os.clock() + Drunk.fadeAfterSeconds)
		return
	end
	local sobering = DrinkEffects.sobering(taken)
	local fromPending = math.min(state.pending, sobering)
	state.pending -= fromPending
	state.level = math.max(0, state.level - (sobering - fromPending))
end

function Drunkenness.cup(player: Player, amount: number, holdSeconds: number)
	local state = states[player]
	if not state or Drunkenness.isDown(player) or state.crashUntil > 0 then
		return
	end
	state.pending += amount
	state.fadeAt = math.max(state.fadeAt, os.clock() + holdSeconds)
end

function Drunkenness.give(player: Player, name: string, seconds: number)
	local state = states[player]
	if not state then
		return
	end
	local untilTime = Workspace:GetServerTimeNow() + seconds
	local effect = (Config.Effects :: any)[name]
	if state.effect == effect and untilTime - state.effectUntil < Config.Timing.publishSeconds then
		return
	end
	state.effect = effect
	state.effectUntil = untilTime
	player:SetAttribute("DrinkEffect", name)
	player:SetAttribute("DrinkEffectUntil", untilTime)
	move(player, state)
end

function Drunkenness.soberUp(player: Player)
	local state = states[player]
	if not state then
		return
	end
	state.level = 0
	state.pending = 0
	setCrash(player, state, 0)
	if state.mode then
		setMode(player, state, nil, 0)
	end
	publish(player, state, true)
end

function Drunkenness.setLevel(player: Player, level: number)
	local state = states[player]
	if not state or state.mode then
		return
	end
	setCrash(player, state, 0)
	state.level = math.clamp(level, 0, Drunk.full - 1)
	state.pending = math.clamp(level, 0, Drunk.full) - state.level
	publish(player, state, true)
end

function Drunkenness.isDown(player: Player): boolean
	local state = states[player]
	return state ~= nil and state.mode ~= nil
end

local function watchSeat(player: Player, state: State, character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
		if state.mode == "Crawl" and player.Character == character then
			pose(player, state)
		end
	end)
end

local function add(player: Player)
	local state: State = {
		level = 0,
		pending = 0,
		shown = 0,
		modeUntil = 0,
		limpUntil = 0,
		stumbleAt = 0,
		crashUntil = 0,
		restAt = 0,
		restUntil = 0,
		effectUntil = 0,
		fadeAt = 0,
	}
	states[player] = state
	player:SetAttribute("Drunk", 0)
	player.CharacterRemoving:Connect(function()
		Carry.drop(player)
	end)
	player.CharacterAdded:Connect(function(character)
		watchSeat(player, state, character)
		if state.mode or state.crashUntil > 0 then
			state.pending = 0
			state.level = math.min(state.level, Drunk.wakeLevel)
			setMode(player, state, nil, 0)
		end
		publish(player, state, true)
	end)
	if player.Character then
		task.spawn(watchSeat, player, state, player.Character)
	end
end

function Drunkenness.start(onPassOut: (Player) -> ())
	Players.PlayerAdded:Connect(add)
	for _, player in Players:GetPlayers() do
		add(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	Carry.start(function(carrier, victim, isCarried)
		local carrierState = states[carrier]
		if carrierState then
			move(carrier, carrierState)
		end
		if isCarried then
			Profiles.add(carrier, "Carries", 1)
		end
		local state = states[victim]
		if state then
			state.limpUntil = if isCarried then 0 else os.clock() + Body.Fall.dropLimpSeconds
			pose(victim, state)
		end
	end)
	freeRemote.OnServerEvent:Connect(Carry.wriggle)
	task.spawn(function()
		while true do
			local dt = task.wait(Drunk.tickSeconds)
			for player, state in states do
				step(player, state, dt, onPassOut)
			end
		end
	end)
end

return Drunkenness

--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local Body = require(ReplicatedStorage.Config.DrunkBody)
local Carry = require(script.Parent.Carry)
local Config = require(ReplicatedStorage.Config.Drinking)
local DrinkEffects = require(ReplicatedStorage.Bar.DrinkEffects)
local Drinks = require(ReplicatedStorage.Bar.Drinks)
local Ragdoll = require(script.Parent.Ragdoll)

local Drunk = Config.Drunk
local FLAT = Vector3.new(1, 0, 1)

type Mode = "Trip" | "Out" | "Crawl"
type State = {
	level: number,
	pending: number,
	shown: number,
	mode: Mode?,
	modeUntil: number,
	limpUntil: number,
	stumbleAt: number,
	slowUntil: number,
	slowWalk: number,
	effect: any?,
	effectUntil: number,
}

local freeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Drunk_Wriggle") :: RemoteEvent

local Drunkenness = {}

local states: { [Player]: State } = {}

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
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

local function move(player: Player, state: State)
	local humanoid = humanoidOf(player)
	if not humanoid then
		return
	end
	local effect = state.effect
	local walk = if effect and effect.walk then effect.walk else 1
	local jump = if effect and effect.jump then effect.jump else 1
	if state.mode == "Crawl" then
		humanoid.WalkSpeed = Body.Crawl.speed
		humanoid.JumpHeight = 0
		return
	end
	local load = if Carry.isCarrying(player) then Body.Carry.walk else 1
	humanoid.WalkSpeed = StarterPlayer.CharacterWalkSpeed * stageOf(state.level).walk * walk * load * state.slowWalk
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
	local isLimp = mode == "Out" or mode == "Trip" or Carry.isCarried(player) or os.clock() < state.limpUntil
	flag(player, "Down", mode ~= nil)
	flag(player, "PassedOut", mode == "Out")
	if isLimp then
		Ragdoll.start(player, character)
	else
		Ragdoll.stop(character)
		if mode == "Crawl" then
			Ragdoll.soften(character)
		else
			Ragdoll.harden(character)
		end
	end
	flag(player, "Crawling", mode == "Crawl" and not isLimp)
	flag(player, "Ragdolled", isLimp)
	if mode == "Out" or mode == "Crawl" then
		addPrompt(player, character)
	else
		removePrompt(character)
	end
	move(player, state)
end

local function setMode(player: Player, state: State, mode: Mode?, seconds: number)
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
	if state.slowUntil > 0 and now >= state.slowUntil then
		state.slowUntil = 0
		state.slowWalk = 1
		move(player, state)
	end
	if not stage then
		state.stumbleAt = 0
		return
	elseif state.stumbleAt == 0 then
		state.stumbleAt = now + stage.least
		return
	elseif now < state.stumbleAt or not isMoving(player) then
		return
	end
	state.slowUntil = now + Body.Stumble.seconds
	state.slowWalk = stage.walk
	move(player, state)
	state.stumbleAt = now + stage.least + math.random() * (stage.most - stage.least)
	if math.random() < stage.trip then
		setMode(player, state, "Trip", Body.Fall.tripSeconds)
		return
	end
	local side = if math.random() < 0.5 then -1 else 1
	player:SetAttribute("StumbleStrength", stage.strength * side)
	player:SetAttribute("Stumbles", ((player:GetAttribute("Stumbles") :: number?) or 0) + 1)
end

local function stepDown(player: Player, state: State, dt: number)
	local now = os.clock()
	if state.mode == "Crawl" and Carry.isCarried(player) then
		state.modeUntil += dt
	end
	if now >= state.modeUntil then
		if state.mode == "Out" then
			state.level = Drunk.wakeLevel
			publish(player, state, true)
			setMode(player, state, "Crawl", Body.Crawl.seconds)
		else
			setMode(player, state, nil, 0)
		end
	elseif state.limpUntil > 0 and now >= state.limpUntil then
		state.limpUntil = 0
		pose(player, state)
	end
	local humanoid = humanoidOf(player)
	local character = player.Character
	if humanoid and character and state.mode ~= "Trip" and character:FindFirstChildOfClass("Tool") then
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
		if state.mode ~= "Trip" then
			return
		end
	end
	if state.pending > 0 then
		local taken = math.min(state.pending, Drunk.absorbPerSecond * dt)
		state.pending -= taken
		state.level = math.min(Drunk.full, state.level + taken)
	elseif state.level > 0 then
		local sober = if state.effect and state.effect.sober then state.effect.sober else 1
		state.level = math.max(0, state.level - Drunk.fadePerSecond * sober * dt)
	end
	publish(player, state, false)
	if state.level >= Drunk.full then
		if leaveSeat(player) then
			state.pending = Drunk.syncStep
			return
		end
		state.pending = 0
		publish(player, state, true)
		onPassOut(player)
		setMode(player, state, "Out", Drunk.outSeconds)
	elseif not state.mode then
		wander(player, state)
	end
end

function Drunkenness.drink(player: Player, taken: { Drinks.Layer })
	local state = states[player]
	if not state or Drunkenness.isDown(player) then
		return
	end
	local pure = DrinkEffects.strength(taken)
	if pure > 0 then
		state.pending += pure * Drunk.perPureOunce
		return
	end
	local sobering = DrinkEffects.sobering(taken)
	local fromPending = math.min(state.pending, sobering)
	state.pending -= fromPending
	state.level = math.max(0, state.level - (sobering - fromPending))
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
	state.level = math.clamp(level, 0, Drunk.full - 1)
	state.pending = math.clamp(level, 0, Drunk.full) - state.level
	publish(player, state, true)
end

function Drunkenness.isDown(player: Player): boolean
	local state = states[player]
	return state ~= nil and state.mode ~= nil
end

local function add(player: Player)
	local state: State = {
		level = 0,
		pending = 0,
		shown = 0,
		modeUntil = 0,
		limpUntil = 0,
		stumbleAt = 0,
		slowUntil = 0,
		slowWalk = 1,
		effectUntil = 0,
	}
	states[player] = state
	player:SetAttribute("Drunk", 0)
	player.CharacterRemoving:Connect(function()
		Carry.drop(player)
	end)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid")
		if state.mode then
			state.level = math.min(state.level, Drunk.wakeLevel)
			setMode(player, state, nil, 0)
		end
		publish(player, state, true)
	end)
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

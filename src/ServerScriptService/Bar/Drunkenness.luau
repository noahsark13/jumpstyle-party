--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.Drinking)
local DrinkEffects = require(ReplicatedStorage.Bar.DrinkEffects)
local Drinks = require(ReplicatedStorage.Bar.Drinks)

local Drunk = Config.Drunk

type State = { level: number, pending: number, shown: number, outUntil: number?, effect: any?, effectUntil: number }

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
	humanoid.WalkSpeed = StarterPlayer.CharacterWalkSpeed * stageOf(state.level).walk * walk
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

local function setOut(player: Player, state: State, out: boolean)
	local humanoid = humanoidOf(player)
	state.outUntil = if out then os.clock() + Drunk.outSeconds else nil
	player:SetAttribute("PassedOut", if out then true else nil)
	if humanoid and (not out or not humanoid.Sit) then
		humanoid.PlatformStand = out
	end
end

local function step(player: Player, state: State, dt: number, onPassOut: (Player) -> ())
	if state.effect and Workspace:GetServerTimeNow() >= state.effectUntil then
		clearEffect(player, state)
	end
	if state.outUntil then
		if os.clock() >= state.outUntil then
			state.level = Drunk.wakeLevel
			setOut(player, state, false)
			publish(player, state, true)
		end
		return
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
		state.pending = 0
		publish(player, state, true)
		onPassOut(player)
		setOut(player, state, true)
	end
end

function Drunkenness.drink(player: Player, taken: { Drinks.Layer })
	local state = states[player]
	if not state or state.outUntil then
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

function Drunkenness.sip(player: Player, amount: number)
	local state = states[player]
	if state and not state.outUntil then
		state.pending += amount
	end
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

function Drunkenness.isOut(player: Player): boolean
	local state = states[player]
	return state ~= nil and state.outUntil ~= nil
end

local function add(player: Player)
	local state: State = { level = 0, pending = 0, shown = 0, effectUntil = 0 }
	states[player] = state
	player:SetAttribute("Drunk", 0)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid")
		if state.outUntil then
			state.level = Drunk.wakeLevel
			setOut(player, state, false)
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

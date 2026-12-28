local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DrunkBody"))
local DownCamera = require(script.Parent:WaitForChild("DownCamera"))
local DrunkPose = require(script.Parent:WaitForChild("DrunkPose"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Settings"):WaitForChild("PlayerSettings"))
local WakeSpot = require(script.Parent:WaitForChild("WakeSpot"))

local FLAT = Vector3.new(1, 0, 1)
local FALLEN = {
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.PlatformStanding] = true,
}
local FLAGS = { "Down", "CarriedBy", "PassedOut" }

local wriggleRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Drunk_Wriggle") :: RemoteEvent
local localPlayer = Players.LocalPlayer

local bodies: { [Player]: DrunkPose.Body } = {}
local animated = false
local safe: CFrame? = nil
local fullWalk: number? = nil
local pacedWalk = 0
local steadyUntil = 0

local function bodyOf(player: Player): DrunkPose.Body?
	local body = bodies[player]
	if body and body.character == player.Character and body.root.Parent then
		return body
	end
	bodies[player] = nil
	local made = player.Character and DrunkPose.new(player.Character)
	bodies[player] = made
	return made
end

local function push(body: DrunkPose.Body)
	local way = body.root.CFrame.LookVector * FLAT * Config.Fall.outPush
	for _, part in body.character:GetChildren() do
		if part:IsA("BasePart") then
			local height = (part.Position.Y - body.root.Position.Y) / body.root.Size.Y
			part.AssemblyLinearVelocity += way * (1 + height)
		end
	end
end

local function standUp(body: DrunkPose.Body)
	local hips = body.character:FindFirstChild("LowerTorso") :: BasePart
	local along = hips.CFrame.UpVector * FLAT
	local facing = if along.Magnitude > 0.2 then along.Unit else (body.root.CFrame.LookVector * FLAT).Unit
	local height = body.humanoid.HipHeight + body.root.Size.Y / 2
	local at = WakeSpot.find(hips.Position, facing, height, safe)
	DrunkPose.getUp(body, (at.Position - hips.Position) * FLAT)
	body.humanoid.EvaluateStateMachine = true
	body.root.CFrame = at
	body.root.AssemblyLinearVelocity = Vector3.zero
	body.root.AssemblyAngularVelocity = Vector3.zero
	body.humanoid:ChangeState(Enum.HumanoidStateType.Running)
end

local function keepUp()
	local body = bodies[localPlayer]
	if not body or localPlayer:GetAttribute("Ragdolled") then
		return
	end
	local isUp = localPlayer:GetAttribute("Crawling") or body.rise > 0
	if isUp and FALLEN[body.humanoid:GetState()] then
		body.humanoid:ChangeState(Enum.HumanoidStateType.Running)
	end
end

local function limit(part: BasePart, topFlat: number, topRise: number, topDrop: number)
	local velocity = part.AssemblyLinearVelocity
	local flat = velocity * FLAT
	local rise = math.clamp(velocity.Y, -topDrop, topRise)
	if flat.Magnitude > topFlat then
		flat = flat.Unit * topFlat
	elseif rise == velocity.Y then
		return
	end
	part.AssemblyLinearVelocity = flat + Vector3.yAxis * rise
end

local function limitFall()
	local body = bodies[localPlayer]
	if not body or not localPlayer:GetAttribute("Ragdolled") or localPlayer:GetAttribute("CarriedBy") then
		return
	end
	for _, part in body.character:GetChildren() do
		if part:IsA("BasePart") then
			limit(part, Config.Fall.topFlat, Config.Fall.topRise, Config.Fall.topDrop)
		end
	end
end

local function steady(part: BasePart)
	local top = Config.Carry.Steady
	limit(part, top.topFlat, top.topRise, top.topDrop)
	local spin = part.AssemblyAngularVelocity
	if spin.Magnitude > top.topSpin then
		part.AssemblyAngularVelocity = spin.Unit * top.topSpin
	end
end

local function carriedCharacter(): Model?
	local carried = localPlayer:GetAttribute("Carrying")
	local victim = if carried then Players:GetPlayerByUserId(carried) else nil
	return victim and victim.Character
end

local function limitCarry()
	local body = bodies[localPlayer]
	if localPlayer:GetAttribute("Carrying") then
		steadyUntil = os.clock() + Config.Carry.Steady.settleSeconds
	end
	if not body or os.clock() >= steadyUntil or localPlayer:GetAttribute("Ragdolled") then
		return
	end
	steady(body.root)
	local carried = carriedCharacter()
	if not carried then
		return
	end
	for _, part in carried:GetChildren() do
		if part:IsA("BasePart") then
			steady(part)
		end
	end
end

local function updatePrompt(player: Player)
	local character = player.Character
	local torso = character and character:FindFirstChild("UpperTorso")
	local prompt = torso and torso:FindFirstChild(Config.Carry.Name)
	if not prompt or not prompt:IsA("ProximityPrompt") then
		return
	end
	local mine = localPlayer:GetAttribute("Carrying") == player.UserId
	local free = player:GetAttribute("CarriedBy") == nil
		and not localPlayer:GetAttribute("Carrying")
		and not localPlayer:GetAttribute("Down")
	prompt.ActionText = if mine then Config.Carry.PutDownText else Config.Carry.PickUpText
	prompt.Enabled = player ~= localPlayer and (mine or free)
end

local function updatePrompts()
	for _, player in Players:GetPlayers() do
		updatePrompt(player)
	end
end

local function watchCharacter(player: Player, character: Model)
	local torso = character:WaitForChild("UpperTorso")
	torso.ChildAdded:Connect(function(child)
		if child.Name == Config.Carry.Name then
			updatePrompt(player)
		end
	end)
	updatePrompt(player)
end

local function watchPlayer(player: Player)
	player:GetAttributeChangedSignal("Stumbles"):Connect(function()
		local body = bodyOf(player)
		if not body or player:GetAttribute("GameView") then
			return
		end
		DrunkPose.stumble(body, player:GetAttribute("StumbleStrength") or 0)
	end)
	player:GetAttributeChangedSignal("Ragdolled"):Connect(function()
		local body = bodyOf(player)
		if not body or player ~= localPlayer then
			return
		elseif player:GetAttribute("Ragdolled") then
			safe = if player:GetAttribute("CarriedBy") then nil else body.root.CFrame
			push(body)
			if not Headset.on() then
				DownCamera.start(body.character)
			end
		else
			DrunkPose.remember(body)
			standUp(body)
			steadyUntil = os.clock() + Config.Carry.Steady.settleSeconds
			DownCamera.finish()
		end
	end)
	if player == localPlayer then
		player:GetAttributeChangedSignal("Resting"):Connect(function()
			local body = bodyOf(player)
			if body then
				body.humanoid.AutoRotate = not player:GetAttribute("Resting")
			end
		end)
		player:GetAttributeChangedSignal("Crawling"):Connect(function()
			local body = bodyOf(player)
			if body then
				body.humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, not player:GetAttribute("Crawling"))
			end
		end)
	end
	for _, name in FLAGS do
		player:GetAttributeChangedSignal(name):Connect(function()
			updatePrompt(player)
		end)
	end
	player.CharacterAdded:Connect(function(character)
		watchCharacter(player, character)
	end)
	if player.Character then
		task.spawn(watchCharacter, player, player.Character)
	end
end

local function pace()
	local body = bodies[localPlayer]
	local share = if body and not localPlayer:GetAttribute("Down") then DrunkPose.pace(body) else 1
	if not body or (share == 1 and not fullWalk) then
		fullWalk = nil
		return
	end
	local humanoid = body.humanoid
	local full = if fullWalk and humanoid.WalkSpeed == pacedWalk then fullWalk else humanoid.WalkSpeed
	humanoid.WalkSpeed = full * share
	pacedWalk = humanoid.WalkSpeed
	fullWalk = if share == 1 then nil else full
end

local function veer()
	local body = bodies[localPlayer]
	if not body or localPlayer:GetAttribute("Down") or localPlayer:GetAttribute("GameView") then
		return
	end
	local angle = if PlayerSettings.isStill() then 0 else DrunkPose.veer(body)
	local heading = body.humanoid.MoveDirection
	if angle == 0 or heading.Magnitude == 0 or body.humanoid.SeatPart then
		return
	end
	body.humanoid:Move(CFrame.Angles(0, -angle, 0) * heading)
end

local function isNear(body: DrunkPose.Body): boolean
	return (body.root.Position - Workspace.CurrentCamera.CFrame.Position).Magnitude <= Config.ViewDistance
end

local function isBusy(player: Player, level: number): boolean
	if
		level >= Config.Sway.startsAt
		or player:GetAttribute("Down")
		or player:GetAttribute("Carrying")
		or player:GetAttribute("Ragdolled")
	then
		return true
	end
	local body = bodies[player]
	return body ~= nil and (body.rise > 0 or body.crawl > 0 or body.carry > 0)
end

local function step(player: Player, dt: number)
	local level = player:GetAttribute("Drunk") or 0
	if not isBusy(player, level) then
		return
	end
	local body = bodyOf(player)
	if not body or not isNear(body) then
		return
	elseif player:GetAttribute("Ragdolled") then
		DrunkPose.remember(body)
		return
	end
	local playing = body.humanoid.SeatPart ~= nil or player:GetAttribute("GameView")
	DrunkPose.apply(
		body,
		if playing then 0 else level,
		player:GetAttribute("Crashing") == true,
		player:GetAttribute("Crawling") == true,
		player:GetAttribute("Resting") == true,
		player:GetAttribute("Carrying") ~= nil,
		dt
	)
end

RunService:BindToRenderStep("DrunkVeer", Enum.RenderPriority.Input.Value + 1, function()
	pace()
	veer()
end)

RunService.PreAnimation:Connect(function()
	animated = true
end)

RunService.PreSimulation:Connect(function(dt)
	if not animated then
		return
	end
	animated = false
	keepUp()
	for _, player in Players:GetPlayers() do
		step(player, dt)
	end
	limitFall()
	limitCarry()
end)

UserInputService.JumpRequest:Connect(function()
	if localPlayer:GetAttribute("CarriedBy") and not localPlayer:GetAttribute("PassedOut") then
		wriggleRemote:FireServer()
	end
end)

localPlayer:GetAttributeChangedSignal("Carrying"):Connect(updatePrompts)
localPlayer:GetAttributeChangedSignal("Down"):Connect(updatePrompts)

Players.PlayerAdded:Connect(watchPlayer)
Players.PlayerRemoving:Connect(function(player)
	bodies[player] = nil
end)
for _, player in Players:GetPlayers() do
	watchPlayer(player)
end

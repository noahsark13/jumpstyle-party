local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DrunkBody"))
local DrunkPose = require(script.Parent:WaitForChild("DrunkPose"))
local Headset = require(ReplicatedStorage:WaitForChild("Vr"):WaitForChild("Headset"))

local FLAT = Vector3.new(1, 0, 1)
local FLOOR_REACH = 8
local WALL_REACH = 2.5
local UPRIGHT = 0.95
local GIVE_UP_SECONDS = 2
local FALLEN = {
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.Physics,
	Enum.HumanoidStateType.PlatformStanding,
}
local FLAGS = { "Down", "CarriedBy", "PassedOut" }

local wriggleRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Drunk_Wriggle") :: RemoteEvent
local localPlayer = Players.LocalPlayer

local bodies: { [Player]: DrunkPose.Body } = {}
local shoveWay = Vector3.zero
local animated = false
local cameraDrop = 0
local standing: { at: CFrame, untilTime: number }? = nil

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

local function characters(): { Instance }
	local list = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

local function push(body: DrunkPose.Body)
	local speed = if localPlayer:GetAttribute("PassedOut") then Config.Fall.outPush else Config.Fall.tripPush
	local way = body.root.CFrame.LookVector * FLAT * speed
	for _, part in body.character:GetChildren() do
		if part:IsA("BasePart") then
			local height = (part.Position.Y - body.root.Position.Y) / body.root.Size.Y
			part.AssemblyLinearVelocity += way * (1 + height)
		end
	end
end

local function standUp(body: DrunkPose.Body)
	local hips = body.character:FindFirstChild("LowerTorso") :: BasePart
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = characters()
	params.RespectCanCollide = true
	local along = hips.CFrame.UpVector * FLAT
	local facing = if along.Magnitude > 0.2 then along.Unit else (body.root.CFrame.LookVector * FLAT).Unit
	local up = Vector3.yAxis * body.root.Size.Y
	local floor = Workspace:Raycast(hips.Position + up / 2, -Vector3.yAxis * FLOOR_REACH, params)
	local height = body.humanoid.HipHeight + body.root.Size.Y / 2
	local ground = if floor then floor.Position else hips.Position - Vector3.yAxis * hips.Size.Z / 2
	local spot = ground + Vector3.yAxis * height
	if not Workspace:Raycast(hips.Position + up / 2, facing * WALL_REACH, params) then
		spot += facing * body.root.Size.Z
	end
	body.humanoid.EvaluateStateMachine = true
	standing = { at = CFrame.lookAlong(spot, facing), untilTime = os.clock() + Config.Fall.settleSeconds }
	body.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
end

local function settle()
	local spot = standing
	local body = spot and bodies[localPlayer]
	if not spot then
		return
	elseif not body or localPlayer:GetAttribute("Ragdolled") then
		standing = nil
		return
	end
	local now = os.clock()
	local state = body.humanoid:GetState()
	if now >= spot.untilTime then
		local upright = body.root.CFrame.UpVector.Y >= UPRIGHT
		if (upright and state == Enum.HumanoidStateType.Running) or now >= spot.untilTime + GIVE_UP_SECONDS then
			standing = nil
			return
		end
		body.humanoid:ChangeState(Enum.HumanoidStateType.Running)
	elseif table.find(FALLEN, state) then
		body.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	body.root.CFrame = spot.at
	body.root.AssemblyLinearVelocity = Vector3.zero
	body.root.AssemblyAngularVelocity = Vector3.zero
end

local function limitLimp(character: Model)
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") and part.AssemblyLinearVelocity.Magnitude > Config.Fall.topSpeed then
			part.AssemblyLinearVelocity = part.AssemblyLinearVelocity.Unit * Config.Fall.topSpeed
		end
	end
end

local function limitCrawl(root: BasePart)
	local velocity = root.AssemblyLinearVelocity
	local flat = velocity * FLAT
	local rise = math.min(velocity.Y, Config.Crawl.topRise)
	if flat.Magnitude > Config.Crawl.topSpeed then
		flat = flat.Unit * Config.Crawl.topSpeed
	elseif rise == velocity.Y then
		return
	end
	root.AssemblyLinearVelocity = flat + Vector3.yAxis * rise
end

local function limitSpeed()
	local body = bodies[localPlayer]
	if not body or localPlayer:GetAttribute("CarriedBy") then
		return
	elseif localPlayer:GetAttribute("Ragdolled") then
		limitLimp(body.character)
	elseif localPlayer:GetAttribute("Crawling") then
		limitCrawl(body.root)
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
		if player == localPlayer then
			shoveWay = body.root.CFrame.RightVector * FLAT
		end
	end)
	player:GetAttributeChangedSignal("Ragdolled"):Connect(function()
		local body = bodyOf(player)
		if not body or player ~= localPlayer then
			return
		elseif player:GetAttribute("Ragdolled") then
			push(body)
		else
			DrunkPose.remember(body)
			standUp(body)
		end
	end)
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

local function shove(body: DrunkPose.Body)
	local lurch = DrunkPose.lurch(body)
	if lurch == 0 or body.humanoid.SeatPart or localPlayer:GetAttribute("Down") then
		return
	end
	local root = body.root
	local velocity = root.AssemblyLinearVelocity
	local walk = body.humanoid.MoveDirection * body.humanoid.WalkSpeed
	local wanted = walk:Dot(shoveWay) + lurch * Config.Stumble.shove
	root.AssemblyLinearVelocity = velocity + shoveWay * (wanted - velocity:Dot(shoveWay))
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
		player:GetAttribute("Crawling") == true,
		player:GetAttribute("Carrying") ~= nil,
		dt
	)
	if player == localPlayer then
		shove(body)
	end
end

local function lowerCamera(dt: number)
	local target = if localPlayer:GetAttribute("Crawling") and not Headset.on() then Config.Crawl.cameraDrop else 0
	if cameraDrop == target then
		return
	end
	cameraDrop += (target - cameraDrop) * (1 - math.exp(-dt * Config.Crawl.blendRate))
	if math.abs(target - cameraDrop) < 0.01 then
		cameraDrop = target
	end
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.CameraOffset = Vector3.new(0, -cameraDrop, 0)
	end
end

RunService.PreAnimation:Connect(function()
	animated = true
end)

RunService.PreSimulation:Connect(function(dt)
	if not animated then
		return
	end
	animated = false
	settle()
	for _, player in Players:GetPlayers() do
		step(player, dt)
	end
	limitSpeed()
	lowerCamera(dt)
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

--!strict
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.DrunkBody)

local Groups = Config.Groups

local ROOT_JOINT = "Root"
local ROOT_PART = "HumanoidRootPart"
local CORE = { "Head", "UpperTorso", "LowerTorso" }

local Ragdoll = {}

local limp: { [Model]: boolean } = {}

local soft: { [Model]: number } = {}

local function groupOf(character: Model, part: BasePart): string
	if limp[character] then
		return Groups.limp
	end
	if not soft[character] then
		return Groups.standing
	end
	return if part.Name == ROOT_PART then Groups.core else Groups.soft
end

local function setGroups(character: Model)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = groupOf(character, part)
		end
	end
end

local function setJoints(character: Model, enabled: boolean)
	for _, joint in character:GetDescendants() do
		if joint:IsA("AnimationConstraint") and joint.Name ~= ROOT_JOINT then
			joint.Enabled = enabled
		end
	end
end

function Ragdoll.own(character: Model, owner: Player?)
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") and part:CanSetNetworkOwnership() then
			part:SetNetworkOwner(owner)
		end
	end
end

function Ragdoll.solid(character: Model, solid: boolean)
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") then
			part.CanCollide = solid and part.Name ~= ROOT_PART
		end
	end
end

function Ragdoll.start(player: Player, character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if limp[character] or not humanoid then
		return
	end
	limp[character] = true
	humanoid.RequiresNeck = false
	humanoid.EvaluateStateMachine = false
	setGroups(character)
	Ragdoll.solid(character, true)
	setJoints(character, false)
	task.spawn(function()
		RunService.Heartbeat:Wait()
		if limp[character] and character.Parent and not player:GetAttribute("CarriedBy") then
			Ragdoll.own(character, player)
		end
	end)
end

function Ragdoll.stop(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not limp[character] then
		return
	end
	limp[character] = nil
	setJoints(character, true)
	soft[character] = os.clock()
	setGroups(character)
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") then
			part.CanCollide = true
		end
	end
	if humanoid then
		humanoid.EvaluateStateMachine = true
		humanoid.RequiresNeck = true
	end
end

local function isInside(character: Model): boolean
	local params = OverlapParams.new()
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	params.MaxParts = 1
	for _, name in CORE do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			if #Workspace:GetPartsInPart(part, params) > 0 then
				return true
			end
		end
	end
	return false
end

function Ragdoll.harden(character: Model)
	if not soft[character] then
		return
	end
	local mark = os.clock()
	soft[character] = mark
	task.delay(Config.Fall.softSeconds, function()
		while soft[character] == mark and character.Parent and isInside(character) do
			task.wait(Config.Fall.clearSeconds)
		end
		if soft[character] == mark and not limp[character] then
			soft[character] = nil
			setGroups(character)
		end
	end)
end

function Ragdoll.soften(character: Model)
	soft[character] = os.clock()
	setGroups(character)
end

local function watchCharacter(character: Model)
	local function join(part: Instance)
		if part:IsA("BasePart") then
			part.CollisionGroup = groupOf(character, part)
		end
	end
	character.DescendantAdded:Connect(join)
	for _, part in character:GetDescendants() do
		join(part)
	end
	character.Destroying:Once(function()
		limp[character] = nil
		soft[character] = nil
	end)
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end
end

PhysicsService:RegisterCollisionGroup(Groups.standing)
PhysicsService:RegisterCollisionGroup(Groups.limp)
PhysicsService:RegisterCollisionGroup(Groups.soft)
PhysicsService:RegisterCollisionGroup(Groups.core)
PhysicsService:CollisionGroupSetCollidable(Groups.standing, Groups.limp, false)
for _, group in { Groups.standing, Groups.limp, Groups.core } do
	PhysicsService:CollisionGroupSetCollidable(Groups.core, group, false)
end
for _, group in PhysicsService:GetRegisteredCollisionGroups() do
	PhysicsService:CollisionGroupSetCollidable(Groups.soft, group.name, false)
end
Players.PlayerAdded:Connect(watchPlayer)
for _, player in Players:GetPlayers() do
	watchPlayer(player)
end

return Ragdoll

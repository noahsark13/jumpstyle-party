local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Intro")).Body

local ARRIVE_AT = "ArriveAt"
local BIND_NAME = "ArrivalBody"

local player = Players.LocalPlayer
local enterRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Intro_Enter")

local ArrivalBody = {}

local character: Model? = nil
local root: BasePart? = nil
local humanoid: Humanoid? = nil
local arrival = CFrame.identity
local place = CFrame.identity
local heading = Vector3.zero
local pace = 0
local entered = false
local connections: { RBXScriptConnection } = {}

local function steer()
	if humanoid then
		humanoid:Move(heading)
	end
end

local function drive()
	steer()
	if root and not root.Anchored then
		root.CFrame = place
		root.AssemblyLinearVelocity = heading * pace
		root.AssemblyAngularVelocity = Vector3.zero
	end
end

local function setBlocker(solid: boolean)
	local colliders = Workspace.Club.Entry:FindFirstChild("EntranceColliders")
	local blocker = colliders and colliders:FindFirstChild("DoorBlocker")
	if blocker then
		blocker.CanCollide = solid
	end
end

function ArrivalBody.ready()
	character = player.Character or player.CharacterAdded:Wait()
	root = character:WaitForChild("HumanoidRootPart")
	humanoid = character:WaitForChild("Humanoid")
	local deadline = os.clock() + Config.ArriveWaitSeconds
	while not player:GetAttribute(ARRIVE_AT) and os.clock() < deadline do
		task.wait()
	end
	arrival = player:GetAttribute(ARRIVE_AT) or root.CFrame
	place = root.CFrame
end

function ArrivalBody.arrival(): CFrame
	return arrival
end

function ArrivalBody.enter()
	if entered then
		return
	end
	entered = true
	setBlocker(false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Last.Value, steer)
	table.insert(connections, RunService.PreSimulation:Connect(drive))
	table.insert(connections, RunService.PostSimulation:Connect(steer))
	enterRemote:FireServer()
end

function ArrivalBody.follow(eye: Vector3, speed: number)
	local spot = Vector3.new(eye.X, arrival.Y, math.max(eye.Z, Config.WaitAt.Z))
	local ahead = arrival.Position - spot
	place = CFrame.new(spot) * arrival.Rotation
	heading = if ahead.Magnitude > Config.ArrivedStuds then ahead.Unit else Vector3.zero
	pace = speed
	humanoid.WalkSpeed = math.max(speed, Config.ArrivedStuds)
end

function ArrivalBody.settle()
	place = arrival
	heading = Vector3.zero
	pace = 0
end

function ArrivalBody.finish(walkSpeed: number)
	ArrivalBody.enter()
	ArrivalBody.settle()
	local deadline = os.clock() + Config.ReleaseWaitSeconds
	while root.Anchored and os.clock() < deadline do
		task.wait()
	end
	drive()
	RunService:UnbindFromRenderStep(BIND_NAME)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	setBlocker(true)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	humanoid.WalkSpeed = walkSpeed
end

return ArrivalBody

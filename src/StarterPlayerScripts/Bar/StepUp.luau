--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending")).StepUp

local STILL = 0.1

type Step = { target: Vector3, goal: Vector3, facing: Vector3, arrived: boolean, cancelled: boolean }

local StepUp = {}

local player = Players.LocalPlayer
local current: Step? = nil
local wanted = false

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

local function plan(character: Model, root: BasePart, target: Vector3): Step?
	local away = flat(target - root.Position)
	if away.Magnitude < STILL then
		return nil
	end
	local facing = away.Unit
	local depth = math.min(away.Magnitude, Config.near)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local wall = Workspace:Raycast(root.Position - Vector3.yAxis * Config.probeDrop, away, params)
	if wall and flat(wall.Normal).Magnitude > STILL then
		facing = -flat(wall.Normal).Unit
		depth = math.max(Config.near, flat(target - wall.Position):Dot(facing) + Config.clearance)
	end
	local level = Vector3.new(root.Position.X, target.Y - Config.edgeDrop, root.Position.Z)
	local edge = Workspace:Raycast(level, flat(target - level), params)
	if edge then
		depth = math.max(depth, flat(target - edge.Position):Dot(facing) + Config.edgeClearance)
	end
	local goal = target - facing * depth - facing:Cross(Vector3.yAxis) * Config.shoulder
	return {
		target = target,
		goal = goal,
		facing = facing,
		arrived = false,
		cancelled = false,
	}
end

function StepUp.toward(target: Vector3)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and root and root:IsA("BasePart")) then
		return
	end
	wanted = true
	local step = current
	if not step or flat(step.target - target).Magnitude > Config.retarget then
		current = plan(character, root, target)
	end
end

function StepUp.step(dt: number)
	local step = current
	if not wanted then
		current = nil
		return
	end
	wanted = false
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not (step and humanoid and root) or step.cancelled then
		return
	elseif humanoid.MoveDirection.Magnitude > STILL or humanoid.Sit then
		step.cancelled = true
		return
	end
	local left = flat(step.goal - root.Position)
	if left.Magnitude < Config.arrive then
		step.arrived = true
	end
	if not step.arrived then
		humanoid:Move(left.Unit * math.min(1, left.Magnitude / Config.slow))
	end
	if left.Magnitude < Config.slow then
		local turned = CFrame.lookAlong(root.Position, step.facing)
		root.CFrame = root.CFrame:Lerp(turned, 1 - math.exp(-dt * Config.turn))
	end
end

return StepUp

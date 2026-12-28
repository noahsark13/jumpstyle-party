--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DrunkBody")).View

local STEP = "DownCamera"

type Look = {
	subject: Part,
	humanoid: Humanoid,
	root: BasePart,
	hips: BasePart,
	params: RaycastParams,
	down: boolean,
}

local DownCamera = {}

local look: Look? = nil

local function stop(current: Look)
	RunService:UnbindFromRenderStep(STEP)
	look = nil
	if Workspace.CurrentCamera.CameraSubject == current.subject then
		Workspace.CurrentCamera.CameraSubject = current.humanoid
	end
	current.subject:Destroy()
end

local function goal(current: Look): Vector3
	local root = current.root
	if not current.down then
		return root.Position + Vector3.yAxis * Config.eyes
	end
	local hips = current.hips.Position
	local floor = Workspace:Raycast(hips, -Vector3.yAxis * Config.floorReach, current.params)
	local bottom = if floor then floor.Position.Y else hips.Y
	return Vector3.new(hips.X, bottom + current.humanoid.HipHeight + root.Size.Y / 2 + Config.eyes, hips.Z)
end

local function follow(dt: number)
	local current = look
	if not current then
		return
	elseif not current.root.Parent or Workspace.CurrentCamera.CameraSubject ~= current.subject then
		stop(current)
		return
	end
	local target = goal(current)
	local at = current.subject.Position:Lerp(target, 1 - math.exp(-dt * Config.rate))
	current.subject.CFrame = CFrame.new(at)
	if not current.down and (at - target).Magnitude <= Config.close then
		stop(current)
	end
end

function DownCamera.start(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local hips = character:FindFirstChild("LowerTorso")
	if not humanoid or not root or not root:IsA("BasePart") or not hips or not hips:IsA("BasePart") then
		return
	end
	if look then
		look.down = true
		return
	elseif Workspace.CurrentCamera.CameraSubject ~= humanoid then
		return
	end
	local bodies: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(bodies, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = bodies
	params.RespectCanCollide = true
	local subject = Instance.new("Part")
	subject.Name = "DownCamera"
	subject.Size = Vector3.one
	subject.Transparency = 1
	subject.Anchored = true
	subject.CanCollide = false
	subject.CanQuery = false
	subject.CanTouch = false
	subject.CFrame = CFrame.new(Workspace.CurrentCamera.Focus.Position)
	subject.Parent = Workspace
	look = {
		subject = subject,
		humanoid = humanoid,
		root = root,
		hips = hips,
		params = params,
		down = true,
	}
	Workspace.CurrentCamera.CameraSubject = subject
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value - 1, follow)
end

function DownCamera.finish()
	if look then
		look.down = false
	end
end

return DownCamera

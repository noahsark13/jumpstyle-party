local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Boards = require(ReplicatedStorage.PitGames.Boards)
local Config = require(ReplicatedStorage.Config.PitGames)
local Pointer = require(script.Parent.Pointer)
local SteadyBody = require(script.Parent.Parent:WaitForChild("Character"):WaitForChild("SteadyBody"))

local D = Config.Darts
local G = Config.Pong

local GAMES = {
	Darts = {
		body = D.Body,
		piece = "Dart",
		scale = D.DartScale,
		place = function(model: Model, at: Vector3): CFrame
			local away = (at - Boards.dartFace(model).Position).Unit
			return CFrame.lookAt(at - away * D.Body.TipAhead, at)
		end,
	},
	Pong = {
		body = G.Body,
		piece = "PongBall",
		scale = 1,
		place = function(_model: Model, at: Vector3): CFrame
			return CFrame.new(at - Vector3.yAxis * G.BallRadius)
		end,
	},
}

local JOINTS = {
	{ part = "RightUpperArm", joint = "RightShoulder" },
	{ part = "RightLowerArm", joint = "RightElbow" },
	{ part = "RightHand", joint = "RightWrist" },
}

local ThrowBody = {}

local bodies = {}
local animated = false

local function bodyOf(model: Model)
	local body = bodies[model]
	if not body then
		body = { weight = 0, thrownAt = -math.huge, character = nil, joints = nil, hand = nil, prop = nil, game = nil }
		bodies[model] = body
	end
	return body
end

local function findJoints(character: Model)
	local joints = {}
	for _, info in JOINTS do
		local part = character:FindFirstChild(info.part)
		local joint = part and part:FindFirstChild(info.joint)
		if not (joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint"))) then
			return nil
		end
		table.insert(joints, joint)
	end
	return joints
end

local function pose(B, since: number): { number }
	local from, to, share = B.Ready, B.Ready, 1
	if since < B.WindupSeconds then
		from, to, share = B.Ready, B.Back, since / B.WindupSeconds
	elseif since < B.WindupSeconds + B.SnapSeconds then
		from, to, share = B.Back, B.Release, (since - B.WindupSeconds) / B.SnapSeconds
	elseif since < B.WindupSeconds + B.SnapSeconds + B.FollowSeconds then
		from, to, share = B.Release, B.Release, 1
	else
		local back = since - B.WindupSeconds - B.SnapSeconds - B.FollowSeconds
		from, to, share = B.Release, B.Ready, math.min(back / B.ReturnSeconds, 1)
	end
	local eased = share * share * (3 - 2 * share)
	local angles = {}
	for index, angle in from do
		angles[index] = angle + (to[index] - angle) * eased
	end
	return angles
end

function ThrowBody.throw(model: Model)
	bodyOf(model).thrownAt = os.clock()
end

function ThrowBody.hand(model: Model): Vector3?
	local hand = bodyOf(model).hand
	local grip = hand and hand:FindFirstChild("RightGripAttachment")
	return if grip then grip.WorldPosition elseif hand then hand.Position else nil
end

function ThrowBody.turnTo(root: BasePart, at: Vector3, toward: Vector3, dt: number, follow: number): boolean
	local flat = (toward - at) * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.1 then
		return true
	end
	root.CFrame = root.CFrame:Lerp(CFrame.lookAlong(at, flat), 1 - math.exp(-dt * follow))
	return root.CFrame.LookVector:Dot(flat.Unit) > 0.999
end

local function hold(model: Model, body, visible: boolean)
	local at = if visible then ThrowBody.hand(model) else nil
	if not at then
		if body.prop then
			body.prop:Destroy()
			body.prop = nil
		end
		return
	end
	if not body.prop then
		local pieces = Pointer.pieces()
		if not pieces then
			return
		end
		body.prop = pieces:WaitForChild(body.game.piece):Clone()
		body.prop:ScaleTo(body.game.scale)
		body.prop.Parent = Workspace.CurrentCamera
	end
	body.prop:PivotTo(body.game.place(model, at))
end

local function update(model: Model, dt: number)
	local userId = model:GetAttribute("Thrower")
	local body = bodyOf(model)
	body.game = GAMES[model:GetAttribute("ThrowGame")] or body.game
	local thrower = userId and Players:GetPlayerByUserId(userId)
	local character = thrower and thrower.Character
	if character ~= body.character then
		body.character = character
		body.joints = if character then findJoints(character) else nil
		body.hand = if character
			then character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
			else nil
		body.weight = 0
	elseif character and not body.joints then
		body.joints = findJoints(character)
		body.hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	end
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		hold(model, body, false)
		return
	end
	local B = body.game.body
	local since = os.clock() - body.thrownAt
	local throwing = since < B.WindupSeconds + B.SnapSeconds + B.FollowSeconds
	local still = root.AssemblyLinearVelocity.Magnitude < B.StillSpeed
	local raised = throwing or (still and model:GetAttribute("Loaded") == true)
	if raised then
		SteadyBody.hold(character)
	end
	body.weight += ((if raised then 1 else 0) - body.weight) * (1 - math.exp(-dt * B.Follow))
	local loaded = since < Boards.releaseSeconds(B) or (raised and not throwing)
	local seen = thrower ~= Players.LocalPlayer or Workspace.CurrentCamera.CameraType ~= Enum.CameraType.Scriptable
	hold(model, body, loaded and seen)
end

function ThrowBody.start()
	local club = Workspace:WaitForChild("Club")
	local pit = club:WaitForChild("GamesPit")
	RunService.PreAnimation:Connect(function()
		animated = true
	end)
	RunService.PreSimulation:Connect(function()
		if not animated then
			return
		end
		animated = false
		local now = os.clock()
		for _, body in bodies do
			if body.joints and body.weight > 0.01 then
				local angles = pose(body.game.body, now - body.thrownAt)
				for index, joint in body.joints do
					joint.Transform =
						joint.Transform:Lerp(CFrame.Angles(math.rad(angles[index]), 0, 0), math.min(body.weight, 1))
				end
			end
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		for _, model in pit:GetChildren() do
			if model:GetAttribute("Thrower") or (bodies[model] and bodies[model].character) then
				update(model, dt)
			end
		end
	end)
end

return ThrowBody

--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending")).DanceSip

local WEIGHT_OFF = 0.01
local NEARLY_STRAIGHT = 0.999
local HINGE = Vector3.xAxis
local JOINTS = {
	Neck = "Head",
	RightShoulder = "RightUpperArm",
	RightElbow = "RightLowerArm",
	RightWrist = "RightHand",
}

type Joint = { joint: any, from: () -> CFrame, to: () -> CFrame }
type Arm = {
	neck: Joint,
	shoulder: Joint,
	elbow: Joint,
	wrist: Joint,
	knuckles: number,
	point: Vector3,
	depth: number,
	weight: number,
	wanted: boolean,
}

local SipArm = {}

local arms: { [Model]: Arm } = {}
local animated = false

local function jointOf(character: Model, name: string): Joint?
	local part = character:FindFirstChild(JOINTS[name])
	local joint: any = part and part:FindFirstChild(name)
	if not joint then
		return nil
	elseif joint:IsA("Motor6D") then
		return {
			joint = joint,
			from = function()
				return joint.C0
			end,
			to = function()
				return joint.C1
			end,
		}
	elseif joint:IsA("AnimationConstraint") and joint.Attachment0 and joint.Attachment1 then
		local from, to = joint.Attachment0, joint.Attachment1
		return {
			joint = joint,
			from = function()
				return from.CFrame
			end,
			to = function()
				return to.CFrame
			end,
		}
	end
	return nil
end

local function armOf(character: Model): Arm?
	local arm = arms[character]
	if arm then
		return arm
	end
	local neck = jointOf(character, "Neck")
	local shoulder = jointOf(character, "RightShoulder")
	local elbow = jointOf(character, "RightElbow")
	local wrist = jointOf(character, "RightWrist")
	if not (neck and shoulder and elbow and wrist) then
		return nil
	end
	local hand = character:FindFirstChild("RightHand") :: BasePart
	local grip = hand:FindFirstChild("RightGripAttachment")
	local made: Arm = {
		neck = neck,
		shoulder = shoulder,
		elbow = elbow,
		wrist = wrist,
		knuckles = if grip and grip:IsA("Attachment") then grip.Position.Y else -hand.Size.Y / 2,
		point = Vector3.zero,
		depth = 0,
		weight = 0,
		wanted = false,
	}
	arms[character] = made
	return made
end

function SipArm.canRaise(character: Model): boolean
	return armOf(character) ~= nil
end

function SipArm.raise(character: Model, point: Vector3, depth: number)
	local arm = armOf(character)
	if arm then
		arm.wanted = true
		arm.point = point
		arm.depth = depth
	end
end

local function basis(along: Vector3, hinge: Vector3): CFrame
	local right = (hinge - along * hinge:Dot(along)).Unit
	return CFrame.fromMatrix(Vector3.zero, right, along, right:Cross(along))
end

local function turned(bone: Vector3, along: Vector3, hinge: Vector3): CFrame
	return basis(along, hinge) * basis(bone, HINGE):Inverse()
end

local function solve(arm: Arm): (CFrame, CFrame)
	local head = arm.neck.from() * arm.neck.joint.Transform * arm.neck.to():Inverse()
	local target = head * arm.point
	local shoulderFrom, shoulderTo = arm.shoulder.from(), arm.shoulder.to()
	local elbowFrom, elbowTo = arm.elbow.from(), arm.elbow.to()
	local palm = arm.wrist.from() * arm.wrist.to():Inverse() * Vector3.new(0, arm.knuckles - arm.depth, 0)
	local upper = elbowFrom.Position - shoulderTo.Position
	local lower = palm - elbowTo.Position
	local a, b = upper.Magnitude, lower.Magnitude
	local away = target - shoulderFrom.Position
	local reach = math.clamp(away.Magnitude, math.abs(a - b) / NEARLY_STRAIGHT, (a + b) * NEARLY_STRAIGHT)
	local along = away.Unit
	local pole = (Config.elbowSide - along * Config.elbowSide:Dot(along)).Unit
	local bend = math.acos(math.clamp((a * a + reach * reach - b * b) / (2 * a * reach), -1, 1))
	local upperAlong = along * math.cos(bend) + pole * math.sin(bend)
	local lowerAlong = (along * reach - upperAlong * a).Unit
	local hinge = upperAlong:Cross(lowerAlong).Unit
	local upperTurn = turned(upper.Unit, upperAlong, hinge)
	local lowerTurn = turned(lower.Unit, lowerAlong, hinge)
	return shoulderFrom.Rotation:Inverse() * upperTurn * shoulderTo.Rotation,
		elbowFrom.Rotation:Inverse() * upperTurn:Inverse() * lowerTurn * elbowTo.Rotation
end

local function blend(entry: Joint, pose: CFrame, weight: number)
	entry.joint.Transform = entry.joint.Transform:Lerp(pose, weight)
end

RunService.PreAnimation:Connect(function()
	animated = true
end)

RunService.PreSimulation:Connect(function(dt)
	if not animated then
		return
	end
	animated = false
	local alpha = 1 - math.exp(-dt * Config.follow)
	for character, arm in arms do
		if not character.Parent then
			arms[character] = nil
			continue
		end
		arm.weight += ((if arm.wanted then 1 else 0) - arm.weight) * alpha
		if not arm.wanted and arm.weight < WEIGHT_OFF then
			arm.weight = 0
		end
		arm.wanted = false
		if arm.weight > 0 then
			blend(arm.neck, CFrame.identity, arm.weight * Config.neckSteady)
			local shoulder, elbow = solve(arm)
			blend(arm.shoulder, shoulder, arm.weight)
			blend(arm.elbow, elbow, arm.weight)
			blend(arm.wrist, CFrame.identity, arm.weight)
		end
	end
end)

return SipArm

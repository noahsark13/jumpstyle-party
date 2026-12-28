--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending")).Carry
local SteadyBody = require(script.Parent.Parent:WaitForChild("Character"):WaitForChild("SteadyBody"))

local UP = Vector3.yAxis
local WEIGHT_OFF = 0.01
local JOINTS = {
	{ part = "RightUpperArm", joint = "RightShoulder", angles = Config.shoulder },
	{ part = "RightLowerArm", joint = "RightElbow", angles = Config.elbow },
	{ part = "RightHand", joint = "RightWrist", angles = Config.wrist },
}

type Joint = { joint: any, pose: CFrame }
type Carry = {
	root: BasePart,
	torso: BasePart,
	rest: number,
	hand: BasePart,
	knuckles: number,
	joints: { Joint },
	weight: number,
	wanted: boolean,
	swing: { CFrame }?,
	swingShare: number,
}

local HoldArm = {}

local carries: { [Model]: Carry } = {}
local animated = false

local function carryOf(character: Model): Carry?
	local carry = carries[character]
	if carry then
		return carry
	end
	local joints: { Joint } = {}
	for _, info in JOINTS do
		local part = character:FindFirstChild(info.part)
		local joint = part and part:FindFirstChild(info.joint)
		if not (joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint"))) then
			return nil
		end
		local angles = info.angles
		table.insert(joints, {
			joint = joint,
			pose = CFrame.Angles(math.rad(angles.X), math.rad(angles.Y), math.rad(angles.Z)),
		})
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local torso = character:FindFirstChild("UpperTorso")
	if not (root and root:IsA("BasePart") and torso and torso:IsA("BasePart")) then
		return nil
	end
	local hand = character:FindFirstChild("RightHand") :: BasePart
	local grip = hand:FindFirstChild("RightGripAttachment")
	carry = {
		root = root,
		torso = torso,
		rest = root.CFrame:PointToObjectSpace(torso.Position).Y,
		hand = hand,
		knuckles = if grip and grip:IsA("Attachment") then grip.Position.Y else -hand.Size.Y / 2,
		joints = joints,
		weight = 0,
		wanted = false,
		swing = nil,
		swingShare = 0,
	}
	carries[character] = carry
	return carry
end

function HoldArm.carry(character: Model): BasePart?
	local carry = carryOf(character)
	if not carry then
		return nil
	end
	carry.wanted = true
	SteadyBody.hold(character)
	return carry.hand
end

function HoldArm.swing(character: Model, angles: { number }, share: number)
	local carry = carryOf(character)
	if carry then
		local poses = {}
		for index, angle in angles do
			poses[index] = CFrame.Angles(math.rad(angle), 0, 0)
		end
		carry.swing = poses
		carry.swingShare = share
	end
end

function HoldArm.canHold(character: Model): boolean
	return carryOf(character) ~= nil
end

function HoldArm.palm(character: Model, depth: number): (BasePart, Vector3)
	local carry = carryOf(character) :: Carry
	return carry.hand, Vector3.yAxis * (carry.knuckles - depth)
end

function HoldArm.pose(character: Model, root: BasePart, height: number, depth: number): CFrame
	local part, palm = HoldArm.palm(character, depth)
	local hand = part.CFrame
	local at = hand * palm
	local up = UP:Lerp(hand.LookVector, Config.tipWithHand).Unit
	local right = root.CFrame.RightVector
	local back = right:Cross(up).Unit
	return CFrame.fromMatrix(at - up * height, up:Cross(back), up, back)
end

function HoldArm.step(dt: number)
	local alpha = 1 - math.exp(-dt * Config.follow)
	for character, carry in carries do
		if not character.Parent then
			carries[character] = nil
			continue
		end
		carry.weight += ((if carry.wanted then 1 else 0) - carry.weight) * alpha
		if not carry.wanted and carry.weight < WEIGHT_OFF then
			carry.weight = 0
		end
		carry.wanted = false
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
	for _, carry in carries do
		if carry.weight > 0 then
			local sway = carry.root.CFrame:ToObjectSpace(carry.torso.CFrame)
			local level = CFrame.identity:Lerp(sway.Rotation:Inverse(), Config.steady)
			carry.rest += (sway.Y - carry.rest) * (1 - math.exp(-dt * Config.restFollow))
			local lift = CFrame.Angles((carry.rest - sway.Y) * Config.counterBob, 0, 0)
			for index, entry in carry.joints do
				local moved = entry.joint.Transform
				local swing = CFrame.identity:Lerp(moved, Config.swing)
				local pose = entry.pose * swing
				if index == 1 then
					pose = level * pose
				elseif index == 2 then
					pose = lift * pose
				end
				entry.joint.Transform = moved:Lerp(pose, carry.weight)
			end
		end
		local swing = carry.swing
		if swing then
			for index, entry in carry.joints do
				entry.joint.Transform = entry.joint.Transform:Lerp(swing[index], carry.swingShare)
			end
			carry.swing = nil
		end
	end
end)

return HoldArm

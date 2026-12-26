--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DrunkBody"))

local Crawl = Config.Crawl
local Sway = Config.Sway
local Stumble = Config.Stumble
local Carry = Config.Carry

local TAU = math.pi * 2
local FLAT = Vector3.new(1, 0, 1)
local HALF_TURN = 90

local JOINTS = {
	Root = "LowerTorso",
	Waist = "UpperTorso",
	Neck = "Head",
	LeftShoulder = "LeftUpperArm",
	RightShoulder = "RightUpperArm",
	LeftElbow = "LeftLowerArm",
	RightElbow = "RightLowerArm",
	LeftWrist = "LeftHand",
	RightWrist = "RightHand",
	LeftHip = "LeftUpperLeg",
	RightHip = "RightUpperLeg",
	LeftKnee = "LeftLowerLeg",
	RightKnee = "RightLowerLeg",
	LeftAnkle = "LeftFoot",
	RightAnkle = "RightFoot",
}

export type Body = {
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	joints: { [string]: AnimationConstraint },
	hipHeight: number,
	pitch: number,
	crawl: number,
	carry: number,
	phase: number,
	seed: number,
	rise: number,
	fallen: { [string]: CFrame },
	lying: CFrame?,
	stumbleAt: number,
	strength: number,
}

local DrunkPose = {}

local function angles(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local function drop(attachment: Attachment?): number
	return if attachment then math.abs(attachment.Position.Y) else 0
end

function DrunkPose.new(character: Model): Body?
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid then
		return nil
	end
	local joints: { [string]: AnimationConstraint } = {}
	for name, partName in JOINTS do
		local part = character:FindFirstChild(partName)
		local joint = part and part:FindFirstChild(name)
		if not joint or not joint:IsA("AnimationConstraint") or not joint.Attachment0 or not joint.Attachment1 then
			return nil
		end
		joints[name] = joint
	end
	local shin = character:FindFirstChild("LeftLowerLeg") :: BasePart
	local hand = character:FindFirstChild("LeftHand") :: BasePart
	local thigh = drop(joints.LeftHip.Attachment1) + drop(joints.LeftKnee.Attachment0)
	local arm = drop(joints.LeftShoulder.Attachment1)
		+ drop(joints.LeftElbow.Attachment0)
		+ drop(joints.LeftElbow.Attachment1)
		+ drop(joints.LeftWrist.Attachment0)
		+ drop(joints.LeftWrist.Attachment1)
		+ hand.Size.Y / 2
	local back = drop(joints.LeftHip.Attachment0)
		+ drop(joints.Waist.Attachment0)
		+ drop(joints.Waist.Attachment1)
		+ drop(joints.LeftShoulder.Attachment0)
	local hipHeight = thigh + shin.Size.Z / 2 + Crawl.clearance
	local reach = arm * math.cos(math.rad(Crawl.elbow))
	local rise = math.deg(math.asin(math.clamp((reach - hipHeight) / back, 0, math.sin(math.rad(Crawl.mostRise)))))
	return {
		character = character,
		root = root,
		humanoid = humanoid,
		joints = joints,
		hipHeight = hipHeight,
		pitch = HALF_TURN - rise,
		crawl = 0,
		carry = 0,
		phase = 0,
		seed = math.random() * TAU,
		rise = 0,
		fallen = {},
		lying = nil,
		stumbleAt = -math.huge,
		strength = 0,
	}
end

function DrunkPose.stumble(body: Body, strength: number)
	body.stumbleAt = os.clock()
	body.strength = strength
end

function DrunkPose.lurch(body: Body): number
	local progress = (os.clock() - body.stumbleAt) / Stumble.seconds
	return if progress > 0 and progress < 1 then math.sin(progress * math.pi) ^ 2 * body.strength else 0
end

function DrunkPose.remember(body: Body)
	for name, joint in body.joints do
		local from, to = joint.Attachment0 :: Attachment, joint.Attachment1 :: Attachment
		if name == "Root" then
			body.lying = to.WorldCFrame
		else
			body.fallen[name] = from.WorldCFrame:ToObjectSpace(to.WorldCFrame)
		end
	end
	body.rise = 1
end

local function rootHeight(body: Body): number
	local attachment = body.joints.Root.Attachment0 :: Attachment
	return body.humanoid.HipHeight + body.root.Size.Y / 2 + attachment.Position.Y
end

local function crawlPose(body: Body, dt: number): { [string]: CFrame }
	local speed = (body.root.AssemblyLinearVelocity * FLAT).Magnitude
	local share = math.min(1, speed / Crawl.strideSpeed)
	body.phase = (body.phase + speed * dt / Crawl.strideStuds) % 1
	local turn = body.phase * TAU
	local swing = math.sin(turn) * Crawl.swing * share
	local leftLift = math.max(0, math.cos(turn)) * Crawl.lift * share
	local rightLift = math.max(0, -math.cos(turn)) * Crawl.lift * share
	local roll = math.sin(turn) * Crawl.roll * share
	local loll = math.sin(os.clock() / Crawl.headSeconds * TAU + body.seed) * Crawl.headDrop
	local pitch = body.pitch
	return {
		Root = CFrame.new(0, body.hipHeight - rootHeight(body), Crawl.back) * angles(-pitch, 0, 0) * angles(0, roll, 0),
		Waist = angles(0, -roll, roll),
		Neck = angles(Crawl.headUp - math.abs(loll), 0, loll),
		LeftShoulder = angles(pitch - Crawl.elbow / 2 + swing, 0, 0),
		RightShoulder = angles(pitch - Crawl.elbow / 2 - swing, 0, 0),
		LeftElbow = angles(Crawl.elbow + leftLift, 0, 0),
		RightElbow = angles(Crawl.elbow + rightLift, 0, 0),
		LeftWrist = CFrame.identity,
		RightWrist = CFrame.identity,
		LeftHip = angles(pitch - swing, 0, 0),
		RightHip = angles(pitch + swing, 0, 0),
		LeftKnee = angles(-HALF_TURN + swing, 0, 0),
		RightKnee = angles(-HALF_TURN - swing, 0, 0),
		LeftAnkle = CFrame.identity,
		RightAnkle = CFrame.identity,
	}
end

local function applyCrawl(body: Body, wanted: boolean, dt: number)
	body.crawl += ((if wanted then 1 else 0) - body.crawl) * (1 - math.exp(-dt * Crawl.blendRate))
	if body.rise > 0 then
		body.crawl = if wanted then 1 else 0
	elseif not wanted and body.crawl < 0.01 then
		body.crawl = 0
	end
	if body.crawl > 0 then
		for name, target in crawlPose(body, dt) do
			local joint = body.joints[name]
			joint.Transform = joint.Transform:Lerp(target, body.crawl)
		end
	end
end

local function applySway(body: Body, level: number)
	local lurch = DrunkPose.lurch(body)
	local amount = math.clamp((level - Sway.startsAt) / (100 - Sway.startsAt), 0, 1)
	local speed = (body.root.AssemblyLinearVelocity * FLAT).Magnitude
	amount *= math.min(1, speed / Sway.fullSpeed) * (1 - body.crawl)
	if amount == 0 and lurch == 0 then
		return
	end
	local now = os.clock()
	local lean = math.sin(now / Sway.leanSeconds * TAU + body.seed) * Sway.lean * amount + lurch * Stumble.lean
	local twist = math.sin(now / Sway.waistSeconds * TAU + body.seed) * Sway.waist * amount
	local feet = Vector3.yAxis * rootHeight(body)
	local joints = body.joints
	joints.Root.Transform = CFrame.new(-feet)
		* angles(-math.abs(lurch) * Stumble.pitch, 0, -lean)
		* CFrame.new(feet)
		* joints.Root.Transform
	joints.Waist.Transform = angles(0, 0, twist + lurch * Stumble.lean / 2) * joints.Waist.Transform
	joints.Neck.Transform = angles(-math.abs(twist), 0, twist) * joints.Neck.Transform
	local arms = math.abs(lurch) * Stumble.arms
	joints.LeftShoulder.Transform = angles(0, 0, -arms) * joints.LeftShoulder.Transform
	joints.RightShoulder.Transform = angles(0, 0, arms) * joints.RightShoulder.Transform
end

local function applyCarry(body: Body, wanted: boolean, dt: number)
	body.carry += ((if wanted then 1 else 0) - body.carry) * (1 - math.exp(-dt * Crawl.blendRate))
	if not wanted and body.carry < 0.01 then
		body.carry = 0
	end
	if body.carry > 0 then
		local shoulder, elbow = body.joints.RightShoulder, body.joints.RightElbow
		local upper, lower = Carry.shoulder, Carry.elbow
		shoulder.Transform = shoulder.Transform:Lerp(angles(upper.X, upper.Y, upper.Z), body.carry)
		elbow.Transform = elbow.Transform:Lerp(angles(lower.X, lower.Y, lower.Z), body.carry)
	end
end

local function applyRise(body: Body, dt: number)
	if body.rise <= 0 then
		return
	end
	body.rise = math.max(0, body.rise - dt / Config.Fall.riseSeconds)
	local share = body.rise * body.rise * (3 - 2 * body.rise)
	for name, joint in body.joints do
		local from = body.fallen[name]
		if name == "Root" and body.lying then
			from = (joint.Attachment0 :: Attachment).WorldCFrame:ToObjectSpace(body.lying)
		end
		if from then
			joint.Transform = joint.Transform:Lerp(from, share)
		end
	end
end

function DrunkPose.apply(body: Body, level: number, crawling: boolean, carrying: boolean, dt: number)
	applyCrawl(body, crawling, dt)
	applySway(body, level)
	applyCarry(body, carrying, dt)
	applyRise(body, dt)
end

return DrunkPose

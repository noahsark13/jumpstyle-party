--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DrunkBody"))

local Crawl = Config.Crawl
local Sway = Config.Sway
local Stumble = Config.Stumble
local Carry = Config.Carry
local Breather = Config.Breather

local TAU = math.pi * 2
local FLAT = Vector3.new(1, 0, 1)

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
	crawlTrack: AnimationTrack,
	restTrack: AnimationTrack,
	crawl: number,
	kneeDepth: number,
	lift: number?,
	carry: number,
	rest: number,
	seed: number,
	rise: number,
	riseSeconds: number,
	fallen: { [string]: CFrame },
	lying: CFrame?,
	stumbleAt: number,
	strength: number,
}

local DrunkPose = {}

local function angles(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local function loadTrack(animator: Animator, id: number): AnimationTrack
	local animation = Instance.new("Animation")
	animation.AnimationId = "rbxassetid://" .. id
	local track = animator:LoadAnimation(animation)
	track.Priority = Enum.AnimationPriority.Action4
	track.Looped = true
	return track
end

function DrunkPose.new(character: Model): Body?
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not root or not root:IsA("BasePart") or not humanoid or not animator then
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
	return {
		character = character,
		root = root,
		humanoid = humanoid,
		joints = joints,
		crawlTrack = loadTrack(animator, Crawl.moveId),
		restTrack = loadTrack(animator, Crawl.restId),
		crawl = 0,
		kneeDepth = shin.Size.Z / 2,
		lift = nil,
		carry = 0,
		rest = 0,
		seed = math.random() * TAU,
		rise = 0,
		riseSeconds = Config.Fall.riseSeconds,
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
	return if progress > 0 and progress < 1 then math.sin(progress ^ Stumble.early * math.pi) ^ 2 * body.strength else 0
end

function DrunkPose.pace(body: Body): number
	local since = os.clock() - body.stumbleAt
	for index = 2, #Stumble.pace do
		local from, to = Stumble.pace[index - 1], Stumble.pace[index]
		if since < to.at then
			local share = math.clamp((since - from.at) / (to.at - from.at), 0, 1)
			local walk = from.walk + (to.walk - from.walk) * share * share * (3 - 2 * share)
			return 1 + (walk - 1) * math.abs(body.strength)
		end
	end
	return 1
end

function DrunkPose.veer(body: Body): number
	local progress = (os.clock() - body.stumbleAt) / Stumble.veerSeconds
	if progress <= 0 or progress >= 1 then
		return 0
	end
	local turn = math.sign(body.strength) * math.abs(body.strength) ^ Stumble.veerPower
	return math.sin(progress ^ Stumble.veerRise * math.pi) * turn * math.rad(Stumble.veerDegrees)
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
	body.riseSeconds = Config.Fall.riseSeconds
end

function DrunkPose.getUp(body: Body, away: Vector3)
	body.riseSeconds = math.max(Config.Fall.riseSeconds, away.Magnitude / Config.Wake.slideSpeed)
end

local function rootHeight(body: Body): number
	local attachment = body.joints.Root.Attachment0 :: Attachment
	return body.humanoid.HipHeight + body.root.Size.Y / 2 + attachment.Position.Y
end

local function playCrawl(body: Body)
	local move, rest = body.crawlTrack, body.restTrack
	local speed = (body.root.AssemblyLinearVelocity * FLAT).Magnitude
	local share = math.clamp(speed / Crawl.fullSpeed, Crawl.leastWeight, 1 - Crawl.leastWeight)
	if move.IsPlaying then
		move:AdjustWeight(share, Crawl.mixSeconds)
		rest:AdjustWeight(1 - share, Crawl.mixSeconds)
	else
		local fade = if body.rise > 0 then 0 else Crawl.fadeSeconds
		move:Play(fade, share)
		rest:Play(fade, 1 - share)
		move.TimePosition = math.random() * move.Length
	end
	move:AdjustSpeed(speed / Crawl.clipSpeed)
end

local function through(joint: AnimationConstraint): CFrame
	local from, to = joint.Attachment0 :: Attachment, joint.Attachment1 :: Attachment
	return from.CFrame * joint.Transform * to.CFrame:Inverse()
end

local function settleKnees(body: Body, dt: number)
	local joints = body.joints
	local hips = through(joints.Root)
	local left = hips * through(joints.LeftHip) * (joints.LeftKnee.Attachment0 :: Attachment).CFrame
	local right = hips * through(joints.RightHip) * (joints.RightKnee.Attachment0 :: Attachment).CFrame
	local floor = -body.root.Size.Y / 2 - body.humanoid.HipHeight
	local wanted = floor + body.kneeDepth - math.min(left.Y, right.Y)
	local lift = body.lift or wanted
	lift += (wanted - lift) * (1 - math.exp(-dt * Crawl.blendRate))
	body.lift = lift
end

local function applyCrawl(body: Body, wanted: boolean, dt: number)
	body.crawl += ((if wanted then 1 else 0) - body.crawl) * (1 - math.exp(-dt * Crawl.blendRate))
	if body.rise > 0 then
		body.crawl = if wanted then 1 else 0
	elseif not wanted and body.crawl < 0.01 then
		body.crawl = 0
	end
	if wanted then
		playCrawl(body)
		if body.crawl > Crawl.settleFrom then
			settleKnees(body, dt)
		end
	elseif body.crawlTrack.IsPlaying then
		body.crawlTrack:Stop(Crawl.fadeSeconds)
		body.restTrack:Stop(Crawl.fadeSeconds)
	end
	if body.crawl == 0 then
		body.lift = nil
	elseif body.lift then
		local root = body.joints.Root
		root.Transform = CFrame.new(0, body.lift * body.crawl, 0) * root.Transform
	end
end

local function applySway(body: Body, level: number, crashing: boolean)
	local lurch = DrunkPose.lurch(body)
	local amount = math.clamp((level - Sway.startsAt) / (100 - Sway.startsAt), 0, 1)
	local speed = (body.root.AssemblyLinearVelocity * FLAT).Magnitude
	amount *= (if crashing then 1 else math.min(1, speed / Sway.fullSpeed)) * (1 - body.crawl)
	if amount == 0 and lurch == 0 then
		return
	end
	local now = os.clock()
	local lean = math.sin(now / Sway.leanSeconds * TAU + body.seed) * Sway.lean * amount + lurch * Stumble.lean
	local twist = math.sin(now / Sway.waistSeconds * TAU + body.seed) * Sway.waist * amount
	local feet = Vector3.yAxis * rootHeight(body)
	local joints = body.joints
	local dip = math.abs(lurch)
	joints.Root.Transform = CFrame.new(-feet)
		* angles(-dip * Stumble.pitch, 0, -lean)
		* CFrame.new(feet)
		* joints.Root.Transform
	joints.Waist.Transform = angles(-dip * Stumble.dip, 0, twist - lurch * Stumble.waist) * joints.Waist.Transform
	joints.Neck.Transform = angles(-math.abs(twist) - dip * Stumble.nod, 0, twist) * joints.Neck.Transform
end

local function applyBreath(body: Body, wanted: boolean, dt: number)
	body.rest += ((if wanted then 1 else 0) - body.rest) * (1 - math.exp(-dt * Breather.rate))
	if not wanted and body.rest < 0.01 then
		body.rest = 0
	end
	if body.rest == 0 then
		return
	end
	local breath = math.sin(os.clock() / Breather.breathSeconds * TAU + body.seed)
	local heave = breath * Breather.heave * body.rest
	local joints = body.joints
	joints.Waist.Transform = angles(heave, 0, 0) * joints.Waist.Transform
	joints.LeftShoulder.Transform = angles(-heave, 0, 0) * joints.LeftShoulder.Transform
	joints.RightShoulder.Transform = angles(-heave, 0, 0) * joints.RightShoulder.Transform
	joints.Neck.Transform = angles(breath * Breather.nod * body.rest - Breather.droop * body.rest, 0, 0)
		* joints.Neck.Transform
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
	body.rise = math.max(0, body.rise - dt / body.riseSeconds)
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

function DrunkPose.apply(
	body: Body,
	level: number,
	crashing: boolean,
	crawling: boolean,
	resting: boolean,
	carrying: boolean,
	dt: number
)
	applyCrawl(body, crawling, dt)
	applyBreath(body, resting and crawling, dt)
	applySway(body, level, crashing)
	applyCarry(body, carrying, dt)
	applyRise(body, dt)
end

return DrunkPose

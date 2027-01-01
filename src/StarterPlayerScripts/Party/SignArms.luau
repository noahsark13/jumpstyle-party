--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hold = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party")).Sign.Hold
local SteadyBody = require(script.Parent.Parent:WaitForChild("Character"):WaitForChild("SteadyBody"))

local WEIGHT_OFF = 0.01
local RIGHT = Vector3.xAxis

type Link = { joint: any, from: CFrame, to: CFrame }
type Arm = {
	links: { Link },
	hand: BasePart,
	palm: Vector3,
	upper: Vector3,
	lower: Vector3,
	weight: number,
	wanted: boolean,
	shoulder: CFrame,
	elbow: CFrame,
}

local SignArms = {}

local bodies: { [Model]: { [string]: Arm } } = {}
local animated = false

local function link(part0: Instance?, part1: Instance?, name: string): Link?
	local joint = part1 and part1:FindFirstChild(name)
	local rig = `{name}RigAttachment`
	local from = part0 and part0:FindFirstChild(rig)
	local to = part1 and part1:FindFirstChild(rig)
	if not (joint and from and from:IsA("Attachment") and to and to:IsA("Attachment")) then
		return nil
	end
	return { joint = joint, from = from.CFrame, to = to.CFrame }
end

local function makeArm(character: Model, side: string): Arm?
	local upper = character:FindFirstChild(`{side}UpperArm`)
	local lower = character:FindFirstChild(`{side}LowerArm`)
	local hand = character:FindFirstChild(`{side}Hand`)
	local shoulder = link(character:FindFirstChild("UpperTorso"), upper, `{side}Shoulder`)
	local elbow = link(upper, lower, `{side}Elbow`)
	local wrist = link(lower, hand, `{side}Wrist`)
	if not (shoulder and elbow and wrist and hand and hand:IsA("BasePart")) then
		return nil
	end
	local grip = hand:FindFirstChild(`{side}GripAttachment`)
	local palm = Vector3.yAxis * (if grip and grip:IsA("Attachment") then grip.Position.Y else -hand.Size.Y / 2)
	return {
		links = { shoulder, elbow, wrist },
		hand = hand,
		palm = palm,
		upper = elbow.from.Position - shoulder.to.Position,
		lower = wrist.from.Position - elbow.to.Position + palm - wrist.to.Position,
		weight = 0,
		wanted = false,
		shoulder = CFrame.identity,
		elbow = CFrame.identity,
	}
end

local function armOf(character: Model, side: string): Arm?
	local arms = bodies[character]
	if not arms then
		arms = {}
		bodies[character] = arms
		character.Destroying:Once(function()
			bodies[character] = nil
		end)
	end
	arms[side] = arms[side] or makeArm(character, side)
	return arms[side]
end

local function along(direction: Vector3): CFrame
	local up = -direction.Unit
	local right = (RIGHT - up * RIGHT:Dot(up)).Unit
	return CFrame.fromMatrix(Vector3.zero, right, up, right:Cross(up))
end

local function bend(upper: Vector3, lower: Vector3, reach: number): number
	local flat = upper.Y * lower.Y + upper.Z * lower.Z
	local deep = upper.Z * lower.Y - upper.Y * lower.Z
	local wanted = (reach ^ 2 - upper:Dot(upper) - lower:Dot(lower)) / 2 - upper.X * lower.X
	local share = math.clamp(wanted / math.sqrt(flat ^ 2 + deep ^ 2), -1, 1)
	return math.max(math.atan2(deep, flat) + math.acos(share), 0)
end

function SignArms.reach(character: Model, side: string, target: Vector3, depth: number, flare: number)
	local arm = armOf(character, side)
	if not arm then
		return
	end
	arm.wanted = true
	SteadyBody.hold(character)
	local lower = arm.lower + Vector3.yAxis * depth
	local offset = target - arm.links[1].from.Position
	local elbow = CFrame.Angles(bend(arm.upper, lower, offset.Magnitude), 0, 0)
	arm.elbow = elbow
	local twist = math.rad(if side == "Right" then -flare else flare)
	arm.shoulder = CFrame.fromAxisAngle(offset.Unit, twist) * along(offset) * along(arm.upper + elbow * lower):Inverse()
end

function SignArms.palm(character: Model, side: string, depth: number): Vector3?
	local arm = armOf(character, side)
	return if arm then arm.hand.CFrame * (arm.palm + Vector3.yAxis * depth) else nil
end

local function isLimp(arm: Arm): boolean
	local joint = arm.links[1].joint
	return joint:IsA("AnimationConstraint") and not joint.Enabled
end

local function pose(arm: Arm)
	for index, turn in { arm.shoulder, arm.elbow, CFrame.identity } do
		local joint = arm.links[index]
		local goal = joint.from.Rotation:Inverse() * turn * joint.to.Rotation
		joint.joint.Transform = joint.joint.Transform:Lerp(goal, arm.weight)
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
	local follow = 1 - math.exp(-dt * Hold.armFollow)
	for _, arms in bodies do
		for _, arm in arms do
			if isLimp(arm) then
				arm.weight = 0
			else
				arm.weight += ((if arm.wanted then 1 else 0) - arm.weight) * follow
				if arm.weight > WEIGHT_OFF then
					pose(arm)
				end
			end
			arm.wanted = false
		end
	end
end)

return SignArms

--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending")).Poses
local SteadyBody = require(script.Parent.Parent:WaitForChild("Character"):WaitForChild("SteadyBody"))

local WEIGHT_OFF = 0.01
local SIDES = { "Right", "Left" }

type Arm = {
	control: IKControl,
	joint: AnimationConstraint?,
	wrist: Attachment,
	knuckles: number,
	goal: Attachment,
	weight: number,
	wanted: boolean,
}
type Reach = { arms: { [string]: Arm }, humanoid: Humanoid }

local ArmReach = {}

local reaches: { [Model]: Reach } = {}

local function isLimp(arm: Arm): boolean
	return arm.joint ~= nil and not arm.joint.Enabled
end

local function letGo(arm: Arm)
	arm.weight = 0
	arm.wanted = false
	arm.control.Weight = 0
	arm.control.Enabled = false
end

local function makeArm(character: Model, humanoid: Humanoid, side: string): Arm?
	local upper = character:FindFirstChild(side .. "UpperArm")
	local hand = character:FindFirstChild(side .. "Hand")
	local wrist = hand and hand:FindFirstChild(side .. "WristRigAttachment")
	if not (upper and hand and hand:IsA("BasePart") and wrist and wrist:IsA("Attachment")) then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local grip = hand:FindFirstChild(side .. "GripAttachment")
	local knuckles = if grip and grip:IsA("Attachment") then grip.Position.Y else -hand.Size.Y / 2
	local goal = Instance.new("Attachment")
	goal.Name = "BarReach"
	goal.Parent = root
	local control = Instance.new("IKControl")
	control.Name = "BarReach" .. side
	control.Type = Enum.IKControlType.Position
	control.ChainRoot = upper
	control.EndEffector = wrist
	control.Target = goal
	control.SmoothTime = 0
	control.Weight = 0
	control.Enabled = false
	control.Parent = humanoid
	local shoulder = upper:FindFirstChild(side .. "Shoulder")
	local joint = if shoulder and shoulder:IsA("AnimationConstraint") then shoulder else nil
	local arm: Arm = {
		control = control,
		joint = joint,
		wrist = wrist,
		knuckles = knuckles,
		goal = goal,
		weight = 0,
		wanted = false,
	}
	if joint then
		joint:GetPropertyChangedSignal("Enabled"):Connect(function()
			if isLimp(arm) then
				letGo(arm)
			end
		end)
	end
	return arm
end

local function forget(character: Model)
	local reach = reaches[character]
	reaches[character] = nil
	if reach then
		for _, arm in reach.arms do
			arm.control:Destroy()
			arm.goal:Destroy()
		end
	end
end

local function reachOf(character: Model): Reach?
	local reach = reaches[character]
	if reach then
		return reach
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end
	reach = { arms = {}, humanoid = humanoid }
	for _, side in SIDES do
		local arm = makeArm(character, humanoid, side)
		if arm then
			reach.arms[side] = arm
		end
	end
	reaches[character] = reach
	character.Destroying:Once(function()
		forget(character)
	end)
	return reach
end

function ArmReach.to(character: Model, side: string, position: Vector3, depth: number)
	local reach = reachOf(character)
	local arm = reach and reach.arms[side]
	if arm and not isLimp(arm) then
		arm.wanted = true
		SteadyBody.hold(character)
		local hand = arm.wrist.Parent :: BasePart
		local fromPalm = arm.wrist.Position - Vector3.yAxis * (arm.knuckles - depth)
		arm.goal.WorldPosition = position + hand.CFrame:VectorToWorldSpace(fromPalm)
	end
end

function ArmReach.weight(character: Model, side: string): number
	local reach = reaches[character]
	local arm = reach and reach.arms[side]
	return if arm then arm.weight else 0
end

function ArmReach.palm(character: Model, side: string): Vector3?
	local reach = reaches[character]
	local arm = reach and reach.arms[side]
	if not arm then
		return nil
	end
	local hand = arm.wrist.Parent :: BasePart
	return hand.CFrame * (Vector3.yAxis * arm.knuckles)
end

function ArmReach.step(dt: number)
	local alpha = 1 - math.exp(-dt * Config.armFollow)
	for character, reach in reaches do
		if not character.Parent then
			forget(character)
			continue
		end
		for _, arm in reach.arms do
			if isLimp(arm) then
				letGo(arm)
			elseif arm.wanted or arm.weight > 0 then
				arm.weight += ((if arm.wanted then 1 else 0) - arm.weight) * alpha
				if not arm.wanted and arm.weight < WEIGHT_OFF then
					arm.weight = 0
				end
				arm.control.Enabled = arm.weight > 0
				arm.control.Weight = arm.weight
			end
			arm.wanted = false
		end
	end
end

return ArmReach

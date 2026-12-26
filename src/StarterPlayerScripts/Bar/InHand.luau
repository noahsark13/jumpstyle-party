--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmReach = require(script.Parent:WaitForChild("ArmReach"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Bartending")).Poses
local HoldArm = require(script.Parent:WaitForChild("HoldArm"))
local SipArm = require(script.Parent:WaitForChild("SipArm"))

local SIDE = "Right"
local HANDS_TOGETHER = 0.05

export type Grip = { point: Vector3, depth: number, stretches: boolean }

local InHand = {}

function InHand.aim(aim: CFrame?, frame: CFrame, current: CFrame, goal: CFrame, alpha: number): CFrame
	local from = aim or frame:ToObjectSpace(current)
	return from:Lerp(frame:ToObjectSpace(goal), alpha)
end

function InHand.follow(character: Model, offset: CFrame, goal: CFrame, grip: Grip, alpha: number): CFrame
	local hand, palm = HoldArm.palm(character, grip.depth)
	local wanted = hand.CFrame:ToObjectSpace(goal)
	local at = palm
	if grip.stretches then
		at = palm:Lerp(wanted * grip.point, ArmReach.weight(character, SIDE) ^ Config.stretchPower)
	end
	local turn = offset.Rotation:Lerp(wanted.Rotation, alpha)
	local place = (offset * grip.point):Lerp(at, alpha)
	return turn + (place - turn * grip.point)
end

function InHand.between(character: Model, held: CFrame, goal: CFrame, lift: number, share: number): CFrame
	local right = ArmReach.palm(character, "Right")
	local left = ArmReach.palm(character, "Left")
	if not (right and left) then
		return held
	end
	local across = right - left
	if across.Magnitude < HANDS_TOGETHER then
		return held
	end
	local turn = CFrame.fromRotationBetweenVectors(goal.RightVector, across.Unit) * goal.Rotation
	local place = turn + (right:Lerp(left, 0.5) - turn.UpVector * lift)
	return held:Lerp(place, share)
end

function InHand.sip(
	character: Model,
	head: BasePart,
	aim: CFrame?,
	offset: CFrame,
	pose: CFrame,
	grip: Grip,
	alpha: number
): (CFrame, CFrame)
	local hand = HoldArm.palm(character, 0)
	local eased = InHand.aim(aim, head.CFrame, hand.CFrame * offset, head.CFrame * pose, alpha)
	SipArm.raise(character, pose * grip.point, grip.depth)
	return InHand.follow(character, offset, head.CFrame * eased, grip, 1), eased
end

return InHand

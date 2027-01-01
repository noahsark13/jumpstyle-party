--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PlayerScripts = script.Parent.Parent
local BeatClock = require(PlayerScripts:WaitForChild("Dancing"):WaitForChild("BeatClock"))
local Hold = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party")).Sign.Hold
local SignArms = require(script.Parent:WaitForChild("SignArms"))

local STANDARD_ROOT_HEIGHT = 2
local LONGEST_STEP = 1 / 30
local TAG_LIFT = "TagLift"
local TAG_STEPS = 50
local FLAT = 0.05

type Whip = { lean: Vector3, speed: Vector3 }
type Joints = { waist: any, neck: any }
export type Pose = {
	up: number,
	speed: number,
	energy: number,
	body: number,
	side: number,
	pump: number,
	whip: Whip,
	turn: CFrame?,
	joints: Joints?,
}

local SignPose = {}

local moving: { [Model]: Pose } = {}
local animated = false

local function mix(from: number, to: number, share: number): number
	return from + (to - from) * share
end

local function eachStep(dt: number, act: (number) -> ())
	local left = math.min(dt, 0.25)
	while left > 0 do
		local step = math.min(left, LONGEST_STEP)
		act(step)
		left -= step
	end
end

local function spring(pose: Pose, goal: number, dt: number)
	eachStep(dt, function(step)
		local pull = (goal - pose.up) * Hold.stiffness - pose.speed * Hold.damping
		pose.speed += pull * step
		pose.up += pose.speed * step
	end)
end

local function swingPole(whip: Whip, goal: Vector3, hold: any, dt: number): Vector3
	eachStep(dt, function(step)
		local pull = (goal - whip.lean) * hold.stiffness - whip.speed * hold.damping
		whip.speed += pull * step
		whip.lean += whip.speed * step
	end)
	return whip.lean
end

local function beatNow(): number
	local bpm, beats = BeatClock.read()
	if not bpm then
		return Workspace:GetServerTimeNow() * Hold.quietRate
	end
	return if bpm > Hold.fastest then beats / 2 else beats
end

local function jointsOf(character: Model): Joints?
	local torso = character:FindFirstChild("UpperTorso")
	local head = character:FindFirstChild("Head")
	local waist = torso and torso:FindFirstChild("Waist")
	local neck = head and head:FindFirstChild("Neck")
	return if waist and neck then { waist = waist, neck = neck } else nil
end

local function inBothHands(character: Model, turn: CFrame, right: Vector3, left: Vector3): CFrame?
	local palmRight = SignArms.palm(character, "Right", 0)
	local palmLeft = SignArms.palm(character, "Left", 0)
	if not (palmRight and palmLeft) then
		return nil
	end
	local wanted, across = turn:VectorToWorldSpace(right - left), palmRight - palmLeft
	local fix = CFrame.fromRotationBetweenVectors(wanted.Unit, across.Unit)
	return CFrame.new((palmRight + palmLeft) / 2) * fix * turn
end

local function holdBoard(
	character: Model,
	place: CFrame,
	turn: CFrame,
	right: Vector3,
	left: Vector3,
	flare: number
): CFrame?
	local middle = (right + left) / 2
	SignArms.reach(character, "Right", place * (right - middle), 0, flare)
	SignArms.reach(character, "Left", place * (left - middle), 0, flare)
	local held = inBothHands(character, turn, right, left)
	return held and held * CFrame.new(-middle)
end

local function upright(torso: CFrame, root: CFrame, share: number): CFrame
	local up = Vector3.new(0, 1, 0):Lerp(torso.UpVector, share).Unit
	local look = torso.LookVector + root.LookVector * share
	local right = look:Cross(up)
	if right.Magnitude < FLAT then
		right = root.RightVector
	end
	return CFrame.lookAlong(Vector3.zero, up:Cross(right), up)
end

local function holdStick(pose: Pose, hold: any, character: Model, root: BasePart, torso: CFrame, dt: number): CFrame?
	local scale = root.Size.Y / STANDARD_ROOT_HEIGHT
	local up = pose.up
	local share = math.clamp(up, 0, 1)
	local rest, high = hold.Rest, hold.Up
	local at = rest.at:Lerp(high.at, up) + hold.arc * math.sin(share * math.pi)
	at += Vector3.new(pose.side * hold.sway, (pose.pump - 0.5 * pose.energy) * hold.pump, 0)
	SignArms.reach(character, "Right", at * scale, hold.depth, mix(rest.flare, high.flare, share))

	local moved = root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
	local drag = (moved * hold.walk):Max(-hold.mostWalk):Min(hold.mostWalk)
	local lean = swingPole(
		pose.whip,
		Vector3.new(
			mix(rest.tilt, high.tilt, up) + pose.pump * hold.nod - pose.speed * hold.drag - drag.Z,
			0,
			mix(rest.roll, high.roll, up) + pose.side * hold.swing - drag.X
		),
		hold,
		dt
	)
	local palm = SignArms.palm(character, "Right", hold.depth)
	return palm
		and CFrame.new(palm)
			* upright(torso, root.CFrame, hold.body)
			* CFrame.Angles(0, 0, -math.rad(lean.Z))
			* CFrame.Angles(math.rad(lean.X), 0, 0)
			* CFrame.new(0, -mix(rest.grip, high.grip, share), 0)
end

local function liftTag(character: Model, lift: number)
	character:SetAttribute(TAG_LIFT, math.round(lift * TAG_STEPS) / TAG_STEPS)
end

function SignPose.letGo(character: Model)
	character:SetAttribute(TAG_LIFT, nil)
end

function SignPose.new(): Pose
	return {
		up = 0,
		speed = 0,
		energy = 0,
		body = 0,
		side = 0,
		pump = 0,
		whip = { lean = Vector3.zero, speed = Vector3.zero },
		turn = nil,
		joints = nil,
	}
end

function SignPose.step(
	pose: Pose,
	hold: any,
	character: Model,
	root: BasePart,
	raised: boolean,
	dancing: boolean,
	dt: number
): CFrame
	local lifted = raised or dancing
	spring(pose, if lifted then 1 else 0, dt)
	local follow = 1 - math.exp(-dt * Hold.energyFollow)
	pose.energy += ((if lifted then 1 else Hold.resting) - pose.energy) * follow
	pose.body += ((if dancing then 0 else pose.energy) - pose.body) * follow
	pose.joints = pose.joints or jointsOf(character)
	moving[character] = pose
	liftTag(character, mix(hold.Rest.tag, hold.Up.tag, math.clamp(pose.up, 0, 1)))

	local scale = root.Size.Y / STANDARD_ROOT_HEIGHT
	local up = pose.up
	local share = math.clamp(up, 0, 1)
	local rest, high = hold.Rest, hold.Up
	local beat = beatNow()
	pose.pump = (0.5 + 0.5 * math.cos(beat * math.pi * 2)) ^ Hold.snap * pose.energy
	pose.side = math.sin((beat + hold.ahead) * math.pi) * pose.energy
	local torso = character:FindFirstChild("UpperTorso") :: BasePart?
	local body = if torso then torso.CFrame else root.CFrame
	if hold.pole then
		return holdStick(pose, hold, character, root, body, dt) or body
	end

	local arc = hold.arc * math.sin(share * math.pi)
	local at = rest.at:Lerp(high.at, up) + arc
	at += Vector3.new(pose.side * hold.sway, (pose.pump - 0.5 * pose.energy) * hold.pump, 0)
	local lean = mix(rest.tilt, high.tilt, up) + pose.pump * hold.nod - pose.speed * Hold.drag
	local place = CFrame.new(at * scale)
		* CFrame.Angles(0, 0, -math.rad(mix(rest.roll, high.roll, up) + pose.side * hold.swing))
		* CFrame.Angles(math.rad(lean), 0, 0)
	local turn = body.Rotation * (pose.turn or place.Rotation)
	pose.turn = place.Rotation
	local flare = mix(rest.flare, high.flare, share)
	local held =
		holdBoard(character, place, turn, rest.right:Lerp(high.right, share), rest.left:Lerp(high.left, share), flare)
	return held or body * place
end

RunService.PreAnimation:Connect(function()
	animated = true
end)

RunService.PreSimulation:Connect(function()
	if not animated then
		return
	end
	animated = false
	for character, pose in moving do
		local joints = pose.joints
		if joints and character.Parent then
			local roll = math.rad(pose.side * Hold.waist) * pose.body
			local nod = math.rad(pose.pump * Hold.head) * pose.body
			joints.waist.Transform = CFrame.Angles(0, 0, -roll) * joints.waist.Transform
			joints.neck.Transform = CFrame.Angles(-nod, 0, roll) * joints.neck.Transform
		end
	end
	table.clear(moving)
end)

return SignPose

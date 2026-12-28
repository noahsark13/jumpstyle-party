local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bar = script.Parent.Parent:WaitForChild("Bar")
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Throwables"))
local HoldArm = require(Bar:WaitForChild("HoldArm"))
local Party = require(ReplicatedStorage.Config:WaitForChild("Party"))

local SIDE = "Right"
local Arm = Config.Arm

export type Held = { hands: { [string]: Model }, player: Player, radius: number }

local Throwables = {}

local props = ReplicatedStorage:WaitForChild("PartyProps"):WaitForChild("Throw")
local swungAt: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any

local function kindOf(id: string)
	return Config.Kinds[Party.Items[id].Kind]
end

function Throwables.new(id: string, _: Tool, player: Player): Held
	local model = props:WaitForChild(kindOf(id).Prop):Clone()
	model:ScaleTo(Config.HeldScale)
	return { hands = { [SIDE] = model }, player = player, radius = model:GetExtentsSize().X / 2 }
end

function Throwables.swing(player: Player)
	swungAt[player] = os.clock()
end

local function mix(from: { number }, to: { number }, share: number): { number }
	local eased = share * share * (3 - 2 * share)
	local angles = {}
	for index, angle in from do
		angles[index] = angle + (to[index] - angle) * eased
	end
	return angles
end

local function pose(since: number): ({ number }?, number)
	if since < Arm.WindupSeconds then
		local share = since / Arm.WindupSeconds
		return mix(Arm.Ready, Arm.Back, share), math.min(1, share * 2)
	end
	since -= Arm.WindupSeconds
	if since < Arm.SnapSeconds then
		return mix(Arm.Back, Arm.Release, since / Arm.SnapSeconds), 1
	end
	since -= Arm.SnapSeconds
	if since < Arm.FollowSeconds then
		return Arm.Release, 1
	end
	since -= Arm.FollowSeconds
	if since < Arm.ReturnSeconds then
		return Arm.Release, 1 - since / Arm.ReturnSeconds
	end
	return nil, 0
end

function Throwables.place(held: Held, character: Model, _: BasePart, _: number, dancing: boolean)
	local model = held.hands[SIDE]
	local hand = character:FindFirstChild("RightHand") :: BasePart
	local since = os.clock() - (swungAt[held.player] or -math.huge)
	local angles, share = pose(since)
	if angles then
		HoldArm.swing(character, angles, share)
	end
	if angles or not dancing then
		HoldArm.carry(character)
	end
	local gone = since >= Config.ReleaseSeconds and since < Config.ReloadSeconds + Config.ReleaseSeconds
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.Transparency = if gone then 1 else 0
		end
	end
	local grip = hand:FindFirstChild("RightGripAttachment")
	local palm = if grip and grip:IsA("Attachment") then grip.WorldPosition else hand.Position
	model:PivotTo(
		hand.CFrame.Rotation * CFrame.Angles(-math.pi / 2, 0, 0) + palm - hand.CFrame.UpVector * held.radius * 0.6
	)
end

function Throwables.show(id: string, view: ViewportFrame)
	local model = props:WaitForChild(kindOf(id).Prop):Clone()
	model:PivotTo(CFrame.identity)
	model.Parent = view
end

return Throwables

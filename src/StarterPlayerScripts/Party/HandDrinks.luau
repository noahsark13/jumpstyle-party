--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Bar = script.Parent.Parent:WaitForChild("Bar")
local configs = ReplicatedStorage:WaitForChild("Config")
local ArmReach = require(Bar:WaitForChild("ArmReach"))
local Bartending = require(configs:WaitForChild("Bartending"))
local Chug = require(configs:WaitForChild("Drinking")).Chug
local Config = require(configs:WaitForChild("Party"))
local HoldArm = require(Bar:WaitForChild("HoldArm"))
local InHand = require(Bar:WaitForChild("InHand"))
local ItemPoses = require(Bar:WaitForChild("ItemPoses"))
local SipArm = require(Bar:WaitForChild("SipArm"))

local Drink = Config.Drink
local Body = Bartending.Grip.body
local SipSound = Bartending.Sounds.Sip
local SIDE = "Right"
local LABEL_OUT = CFrame.Angles(0, math.pi, 0)

export type Held = {
	hands: { [string]: Model },
	tool: Tool,
	opened: boolean,
	sips: number,
	sipUntil: number,
	gulpAt: number,
	chugging: boolean,
	frame: BasePart?,
	offset: CFrame,
	aim: CFrame?,
	sipAim: CFrame?,
}

local HandDrinks = {}

local models = ReplicatedStorage:WaitForChild("PartyProps"):WaitForChild("Drinks")
local random = Random.new()

local function sipsOf(tool: Tool): number
	return tool:GetAttribute("Sips") :: number? or 0
end

local function showOpened(model: Model)
	local cap = model:FindFirstChild("Cap")
	local hole = model:FindFirstChild("Hole")
	if cap then
		cap:Destroy()
	end
	if hole and hole:IsA("BasePart") then
		hole.Transparency = 0
	end
end

function HandDrinks.new(id: string, tool: Tool): Held
	local model = models:WaitForChild(Config.Items[id].Model):Clone()
	model:ScaleTo(Drink.Scale)
	local opened = tool:GetAttribute("Opened") == true
	if opened then
		showOpened(model)
	end
	return {
		hands = { [SIDE] = model },
		tool = tool,
		opened = opened,
		sips = sipsOf(tool),
		sipUntil = 0,
		gulpAt = 0,
		chugging = false,
		frame = nil,
		offset = CFrame.identity,
		aim = nil,
		sipAim = nil,
	}
end

local function play(model: Model, id: string, volume: number)
	local part = model.PrimaryPart :: BasePart
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMaxDistance = Bartending.HearDistance
	sound.RollOffMinDistance = Bartending.FullVolumeDistance
	sound.Parent = part
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
end

local function gulp(model: Model)
	play(model, SipSound.ids[random:NextInteger(1, #SipSound.ids)], SipSound.volume)
end

local function flick(cap: BasePart)
	local loose = cap:Clone()
	local at = cap.CFrame
	local velocity = at:VectorToWorldSpace(Drink.CapSpeed)
	local age = 0
	loose.Parent = Workspace.CurrentCamera
	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		age += dt
		if age >= Drink.CapSeconds then
			connection:Disconnect()
			loose:Destroy()
			return
		end
		velocity -= Vector3.yAxis * Drink.CapGravity * dt
		local spin = CFrame.Angles(Drink.CapSpin * age, 0, 0)
		at += velocity * dt
		loose.CFrame = at * spin
		loose.Transparency = math.max(0, 1 - (Drink.CapSeconds - age) / Drink.CapFade)
	end)
end

local function open(held: Held, model: Model)
	held.opened = true
	local cap = model:FindFirstChild("Cap") :: BasePart?
	local sound = if cap then Drink.Sounds.Cap else Drink.Sounds.Can
	play(model, sound.id, sound.volume)
	if cap then
		flick(cap)
	end
	showOpened(model)
end

local function listen(held: Held, model: Model)
	local now = os.clock()
	if held.tool:GetAttribute("Opened") and not held.opened then
		open(held, model)
	end
	local sips = sipsOf(held.tool)
	if sips ~= held.sips then
		held.sips = sips
		held.sipUntil = now + Bartending.Poses.sipSeconds
		gulp(model)
	end
	local chugging = held.tool:GetAttribute("Chugging") == true
	if chugging and not held.chugging then
		held.gulpAt = now + Chug.raiseSeconds
	elseif held.chugging and not chugging then
		held.sipUntil = now + Chug.lowerSeconds
	end
	held.chugging = chugging
	if chugging and now >= held.gulpAt then
		held.gulpAt = now + Chug.gulpSeconds
		gulp(model)
	end
end

function HandDrinks.place(held: Held, character: Model, root: BasePart, dt: number, dancing: boolean)
	local model = held.hands[SIDE]
	listen(held, model)
	local hand = character:FindFirstChild("RightHand") :: BasePart
	local head = character:FindFirstChild("Head") :: BasePart?
	local size = model:GetScale()
	local height = model:GetAttribute("Height") :: number * size
	local radius = model:GetAttribute("Radius") :: number * size
	local drinking = head ~= nil and (held.chugging or os.clock() < held.sipUntil)
	local goal = nil
	local canHold = HoldArm.canHold(character)
	local frame = if canHold then hand else root
	local tilt = if model:FindFirstChild("Glass") then Drink.BottleTilt else Drink.CanTilt
	local lip = model:GetAttribute("Lip") :: number * size
	if drinking and head then
		goal = ItemPoses.drink(root, head, tilt, height, lip) * LABEL_OUT
	elseif canHold then
		if not dancing then
			HoldArm.carry(character)
		end
		goal = HoldArm.pose(character, root, height * Body.height, radius * Body.depth)
	else
		goal = ItemPoses.hold(root)
	end
	local wanted = frame.CFrame:ToObjectSpace(goal)
	if not held.frame then
		held.offset = wanted
	elseif held.frame ~= frame then
		held.offset = frame.CFrame:ToObjectSpace(model:GetPivot())
	end
	held.frame = frame
	local alpha = 1 - math.exp(-dt * Bartending.Poses.follow)
	local grip = { point = Vector3.yAxis * height * Body.height, depth = radius * Body.depth, stretches = false }
	local steady = dancing and drinking and canHold and SipArm.canRaise(character)
	if steady and head then
		local pose = ItemPoses.drinkFromHead(root, tilt, height, lip) * LABEL_OUT
		held.aim = nil
		held.offset, held.sipAim = InHand.sip(character, head, held.sipAim, held.offset, pose, grip, alpha)
	elseif drinking and canHold then
		local current = frame.CFrame * held.offset
		held.aim = InHand.aim(held.aim, root.CFrame, current, goal, alpha)
		local aim = root.CFrame * held.aim :: CFrame
		ArmReach.to(character, SIDE, aim * grip.point, grip.depth)
		held.offset = InHand.follow(character, held.offset, aim, grip, alpha)
	elseif canHold then
		held.aim = nil
		held.offset = InHand.follow(character, held.offset, goal, grip, alpha)
	else
		held.offset = held.offset:Lerp(wanted, alpha)
	end
	if not steady then
		held.sipAim = nil
	end
	model:PivotTo(frame.CFrame * held.offset)
end

function HandDrinks.show(id: string, view: ViewportFrame)
	local info = Config.Items[id]
	local model = models:WaitForChild(info.Model):Clone()
	local lean = CFrame.Angles(0, math.rad(Drink.ShowTurn), math.rad(Drink.ShowLean))
	model:PivotTo(CFrame.new(info.View.focus) * lean * CFrame.new(-info.View.focus))
	model.Parent = view
end

return HandDrinks

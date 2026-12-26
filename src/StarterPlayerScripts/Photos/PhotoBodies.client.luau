local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Bar = script.Parent.Parent:WaitForChild("Bar")
local ArmReach = require(Bar:WaitForChild("ArmReach"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))
local DanceSpotter = require(script.Parent.Parent:WaitForChild("Dancing"):WaitForChild("DanceSpotter"))
local FlashLight = require(script.Parent.FlashLight)
local HoldArm = require(Bar:WaitForChild("HoldArm"))
local InHand = require(Bar:WaitForChild("InHand"))
local PhotoLooks = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PhotoLooks"))
local PhotoPaper = require(script.Parent.PhotoPaper)
local PhotoPoses = require(script.Parent.PhotoPoses)

local Pose = Config.Pose

type Body = {
	item: string,
	id: string?,
	prop: Model,
	offset: CFrame?,
	aim: CFrame?,
	mode: string?,
	both: number,
	tool: Tool,
}

local localPlayer = Players.LocalPlayer
local props = ReplicatedStorage:WaitForChild("PhotoProps")
local eventRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Photo_Event")
local bodies: { [Player]: Body } = {}

local function forget(player: Player)
	local body = bodies[player]
	if body then
		bodies[player] = nil
		body.prop:Destroy()
	end
end

local function photoTool(character: Model): Tool?
	local tool = character:FindFirstChildOfClass("Tool")
	return if tool and tool:GetAttribute("PhotoItem") then tool else nil
end

local function makeProp(tool: Tool, item: string, id: string?): Model
	local camera = if tool:GetAttribute("Look") then "DisposableCamera" else "Camera"
	local prop = props:WaitForChild(if item == "Camera" then camera else "Print"):Clone()
	if item == "Camera" then
		prop:ScaleTo(Pose.scale)
		local look = PhotoLooks.Looks[tool:GetAttribute("Look")]
		if look then
			for name, colour in look.Sleeve do
				prop[name].Color = colour
			end
		end
	elseif id then
		PhotoPaper.printOnly(PhotoPaper.make(id, prop.PrimaryPart.Face), false)
	end
	prop.Parent = Workspace.CurrentCamera
	return prop
end

local function bodyOf(player: Player, tool: Tool): Body
	local body = bodies[player]
	if body and body.tool == tool then
		return body
	end
	forget(player)
	local item = tool:GetAttribute("PhotoItem")
	local id = tool:GetAttribute("PhotoId")
	body = {
		item = item,
		id = id,
		prop = makeProp(tool, item, id),
		offset = nil,
		aim = nil,
		mode = nil,
		both = 0,
		tool = tool,
	}
	bodies[player] = body
	return body
end

local function setHidden(prop: Model, hidden: boolean)
	for _, part in prop:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

local function frameOf(character: Model, root: BasePart, aim: string?): CFrame
	local torso = character:FindFirstChild("UpperTorso")
	if aim or not torso then
		return root.CFrame
	end
	local lean = root.CFrame.Rotation:Lerp(torso.CFrame.Rotation, Pose.sway)
	return lean + torso.Position
end

local function dangleCamera(body: Body, character: Model, root: BasePart, alpha: number)
	local hand = HoldArm.palm(character, 0)
	local hands = Pose.hands * Pose.scale
	local goal = HoldArm.pose(character, root, 0, 0) * CFrame.new(-hands)
	local offset = body.offset or hand.CFrame:ToObjectSpace(goal)
	body.aim = nil
	body.both -= body.both * alpha
	body.offset = InHand.follow(character, offset, goal, { point = hands, depth = 0, stretches = false }, alpha)
	local held = hand.CFrame * body.offset :: CFrame
	body.prop:PivotTo(InHand.between(character, held, goal, hands.Y, body.both))
end

local function holdCamera(body: Body, character: Model, root: BasePart, head: BasePart, aim: string?, alpha: number)
	local hand = HoldArm.palm(character, 0)
	local hands = Pose.hands * Pose.scale
	local point = hands * Vector3.new(if aim == "Selfie" then -1 else 1, 1, 1)
	local frame = frameOf(character, root, aim)
	local goal = if aim then PhotoPoses.item(root, head, body.item, aim) else frame * PhotoPoses.carry(root)
	local offset = body.offset or hand.CFrame:ToObjectSpace(goal)
	if body.mode ~= aim then
		body.mode = aim
		body.aim = nil
	end
	body.aim = InHand.aim(body.aim, frame, hand.CFrame * offset, goal, alpha)
	local at = frame * body.aim :: CFrame
	ArmReach.to(character, "Right", at * point, 0)
	if aim ~= "Selfie" then
		ArmReach.to(character, "Left", at * (hands * Vector3.new(-1, 1, 1)), 0)
	end
	body.offset = InHand.follow(character, offset, at, { point = point, depth = 0, stretches = true }, alpha)
	local reached = ArmReach.weight(character, "Right") * ArmReach.weight(character, "Left")
	body.both += ((if aim == "Selfie" then 0 else reached) - body.both) * alpha
	local held = hand.CFrame * body.offset :: CFrame
	body.prop:PivotTo(InHand.between(character, held, at, hands.Y, body.both))
end

local function update(player: Player, dt: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local head = character and character:FindFirstChild("Head")
	local tool = character and photoTool(character)
	local near = root and (root.Position - Workspace.CurrentCamera.CFrame.Position).Magnitude < Pose.distance
	if not (root and head and tool and near) then
		forget(player)
		return
	end
	local body = bodyOf(player, tool)
	local aim = character:GetAttribute("PhotoAim")
	if player == localPlayer then
		aim = localPlayer:GetAttribute("CameraUp")
		setHidden(body.prop, aim ~= nil or head.LocalTransparencyModifier >= 1)
	end
	local alpha = 1 - math.exp(-dt * Pose.follow)
	if body.item == "Camera" and HoldArm.canHold(character) then
		if not aim and DanceSpotter.isDancing(character) then
			dangleCamera(body, character, root, alpha)
		else
			holdCamera(body, character, root, head, aim, alpha)
		end
		return
	end
	local wanted = root.CFrame:ToObjectSpace(PhotoPoses.item(root, head, body.item, aim))
	local offset = body.offset or wanted
	offset = offset:Lerp(wanted, alpha)
	body.offset = offset
	local at = root.CFrame * offset
	body.prop:PivotTo(at)
	if body.item == "Camera" then
		local hands = Pose.hands * Pose.scale
		local mirror = if aim == "Selfie" then -1 else 1
		ArmReach.to(character, "Right", at * (hands * Vector3.new(mirror, 1, 1)), 0)
		if aim ~= "Selfie" then
			ArmReach.to(character, "Left", at * (hands * Vector3.new(-1, 1, 1)), 0)
		end
	else
		ArmReach.to(character, "Right", at * Pose.photoHand, 0)
	end
end

local function playAt(place: Vector3, sound)
	local part = Instance.new("Attachment")
	part.Position = place
	part.Parent = Workspace.Terrain
	local player = Instance.new("Sound")
	player.SoundId = sound.id
	player.Volume = sound.volume
	player.RollOffMaxDistance = 60
	player.Parent = part
	player.Ended:Once(function()
		part:Destroy()
	end)
	player:Play()
end

local function eject(player: Player)
	local body = bodies[player]
	if not body or body.item ~= "Camera" then
		return
	end
	local print = props.Print:Clone()
	print.Parent = body.prop
	local began = os.clock()
	while body.prop.Parent do
		local since = os.clock() - began
		if since > Config.Eject.seconds + Config.Eject.holdSeconds then
			break
		end
		local done = math.min(since / Config.Eject.seconds, 1)
		print:ScaleTo(Pose.scale * (Config.Eject.leastScale + (1 - Config.Eject.leastScale) * done))
		local inside = print.PrimaryPart.Size.Y / 2 - done * Config.Eject.length
		local slot = body.prop.PrimaryPart.Slot.WorldCFrame
		print:PivotTo(slot * CFrame.new(0, 0, inside) * CFrame.Angles(math.rad(90), 0, 0))
		if player == localPlayer and localPlayer:GetAttribute("CameraUp") then
			setHidden(print, true)
		end
		RunService.RenderStepped:Wait()
	end
	print:Destroy()
end

eventRemote.OnClientEvent:Connect(function(packet)
	if packet.kind ~= "Shot" then
		return
	end
	local player = Players:GetPlayerByUserId(packet.userId)
	local body = player and bodies[player]
	if not body then
		return
	end
	local at = body.prop:GetPivot()
	playAt(at.Position, Config.Sounds.shutter)
	if player ~= localPlayer then
		FlashLight.fire(
			at,
			if player.Character:GetAttribute("PhotoAim") == "Selfie"
				then Config.Flash.selfieBrightness
				else Config.Flash.brightness
		)
	end
	task.wait(Config.Eject.startAfter)
	playAt(body.prop:GetPivot().Position, Config.Sounds.print)
	eject(player)
end)

RunService.RenderStepped:Connect(function(dt)
	for _, player in Players:GetPlayers() do
		update(player, dt)
	end
end)
Players.PlayerRemoving:Connect(forget)

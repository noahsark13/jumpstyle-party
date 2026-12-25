local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ArmReach = require(script.Parent.Parent:WaitForChild("Bar"):WaitForChild("ArmReach"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Photos"))
local FlashLight = require(script.Parent.FlashLight)
local PhotoLooks = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PhotoLooks"))
local PhotoPaper = require(script.Parent.PhotoPaper)
local PhotoPoses = require(script.Parent.PhotoPoses)

local Pose = Config.Pose

type Body = { item: string, id: string?, prop: Model, offset: CFrame?, tool: Tool }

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
	body = { item = item, id = id, prop = makeProp(tool, item, id), offset = nil, tool = tool }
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
	local wanted = root.CFrame:ToObjectSpace(PhotoPoses.item(root, head, body.item, aim))
	local offset = body.offset or wanted
	offset = offset:Lerp(wanted, 1 - math.exp(-dt * Pose.follow))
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

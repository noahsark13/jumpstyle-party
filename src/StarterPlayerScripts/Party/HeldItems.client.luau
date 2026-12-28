local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Bar = script.Parent.Parent:WaitForChild("Bar")
local ArmReach = require(Bar:WaitForChild("ArmReach"))
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party"))
local DanceSpotter = require(script.Parent.Parent:WaitForChild("Dancing"):WaitForChild("DanceSpotter"))
local GlowSticks = require(script.Parent:WaitForChild("GlowSticks"))
local HandDrinks = require(script.Parent:WaitForChild("HandDrinks"))
local HoldArm = require(Bar:WaitForChild("HoldArm"))
local Signs = require(script.Parent:WaitForChild("Signs"))
local Sparkler = require(script.Parent:WaitForChild("Sparkler"))
local Throwables = require(script.Parent:WaitForChild("Throwables"))

local Pose = Config.Pose
local STANDARD_ROOT_HEIGHT = 2
local TAU = math.pi * 2
local MIRROR = { Right = 1, Left = -1 }
local MAKERS: { [string]: any } = {
	Sparkler = Sparkler,
	GlowStick = GlowSticks,
	Sign = Signs,
	Drink = HandDrinks,
	Throwable = Throwables,
}

local localPlayer = Players.LocalPlayer
local bodies = {}

local function forget(player: Player)
	local body = bodies[player]
	if body then
		bodies[player] = nil
		for _, model in body.item.hands do
			model:Destroy()
		end
	end
end

local function partyTool(character: Model): Tool?
	local tool = character:FindFirstChildOfClass("Tool")
	return if tool and tool:GetAttribute("PartyItem") then tool else nil
end

local function bodyOf(player: Player, tool: Tool)
	local body = bodies[player]
	if body and body.tool == tool then
		return body
	end
	forget(player)
	local id = tool:GetAttribute("PartyItem")
	local maker = MAKERS[Config.Items[id].Make]
	body = {
		tool = tool,
		id = id,
		maker = maker,
		item = maker.new(id, tool, player),
		upright = 0,
		wave = 0,
	}
	bodies[player] = body
	return body
end

local function inHand(root: BasePart, hand: BasePart, side: string, upright: number, lean: number): CFrame
	local grip = hand:FindFirstChild(`{side}GripAttachment`)
	local held = if grip and grip:IsA("Attachment") then grip.WorldCFrame else hand.CFrame
	local raised = root.CFrame.Rotation * CFrame.Angles(-math.rad(Pose.tilt), 0, math.rad(lean))
	local turned = held.Rotation:Lerp(raised, upright)
	return turned + held.Position
end

local function show(model: Model)
	if not model.Parent then
		model.Parent = Workspace.CurrentCamera
	end
end

local function hideFromOwnEyes(body, character: Model)
	local hidden = character.Head.LocalTransparencyModifier >= 1
	for _, model in body.item.hands do
		for _, part in model:GetChildren() do
			part.LocalTransparencyModifier = if hidden then 1 else 0
			local face = part:FindFirstChildOfClass("SurfaceGui")
			if face then
				face.Enabled = not hidden
			end
		end
	end
end

local function wave(body, character: Model, root: BasePart, dancing: boolean, dt: number)
	local scale = root.Size.Y / STANDARD_ROOT_HEIGHT
	local info = Config.Items[body.id]
	local waving = if dancing then info.Lift else body.tool:GetAttribute("Raised")
	local alpha = 1 - math.exp(-dt * Pose.follow)
	body.wave += ((if waving then 1 else 0) - body.wave) * alpha
	body.upright += ((if waving then 1 else info.Steady or 0) - body.upright) * alpha
	local sway = math.sin(Workspace:GetServerTimeNow() / Pose.swaySeconds * TAU)
	if not waving and not dancing and not Config.Makes[info.Make].armsDown then
		HoldArm.carry(character)
	end
	for side, model in body.item.hands do
		local hand = character:FindFirstChild(`{side}Hand`)
		if not hand then
			continue
		end
		if waving then
			local up = Pose.up * Vector3.new(MIRROR[side], 1, 1) + Pose.sway * sway
			ArmReach.to(character, side, root.CFrame * (up * scale), 0)
		end
		local place = inHand(root, hand, side, body.upright, -sway * Pose.swayTilt * body.wave)
		model:PivotTo(place * CFrame.new(0, info.Raise, 0))
		show(model)
	end
	body.maker.burn(body.item, body.id)
end

local function update(player: Player, dt: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local tool = character and partyTool(character)
	local near = root and (root.Position - Workspace.CurrentCamera.CFrame.Position).Magnitude < Pose.distance
	if not (root and tool and near and character:FindFirstChild("RightHand")) then
		forget(player)
		return
	end
	local body = bodyOf(player, tool)
	local dancing = DanceSpotter.isDancing(character)
	if body.maker.place then
		body.maker.place(body.item, character, root, dt, dancing)
		for _, model in body.item.hands do
			show(model)
		end
	else
		wave(body, character, root, dancing, dt)
	end
	if player == localPlayer then
		hideFromOwnEyes(body, character)
	end
end

RunService.RenderStepped:Connect(function(dt)
	for _, player in Players:GetPlayers() do
		update(player, dt)
	end
end)
Players.PlayerRemoving:Connect(forget)

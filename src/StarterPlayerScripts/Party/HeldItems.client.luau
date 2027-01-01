local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Bar = script.Parent.Parent:WaitForChild("Bar")
local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Party"))
local DanceSpotter = require(script.Parent.Parent:WaitForChild("Dancing"):WaitForChild("DanceSpotter"))
local GlowSticks = require(script.Parent:WaitForChild("GlowSticks"))
local HandDrinks = require(script.Parent:WaitForChild("HandDrinks"))
local HoldArm = require(Bar:WaitForChild("HoldArm"))
local Signs = require(script.Parent:WaitForChild("Signs"))
local Sparkler = require(script.Parent:WaitForChild("Sparkler"))
local Throwables = require(script.Parent:WaitForChild("Throwables"))

local Pose = Config.Pose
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
	}
	bodies[player] = body
	return body
end

local function inHand(hand: BasePart, side: string): CFrame
	local grip = hand:FindFirstChild(`{side}GripAttachment`)
	return if grip and grip:IsA("Attachment") then grip.WorldCFrame else hand.CFrame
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

local function carry(body, character: Model, dancing: boolean)
	local info = Config.Items[body.id]
	if not dancing and not Config.Makes[info.Make].armsDown then
		HoldArm.carry(character)
	end
	for side, model in body.item.hands do
		local hand = character:FindFirstChild(`{side}Hand`)
		if hand then
			model:PivotTo(inHand(hand, side) * CFrame.new(0, info.Raise, 0))
			show(model)
		end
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
		carry(body, character, dancing)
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

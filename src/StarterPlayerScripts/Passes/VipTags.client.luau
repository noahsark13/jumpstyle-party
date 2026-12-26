local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Passes")).Vip.Tag

local ATTRIBUTE = "Vip"
local SWEEP_FROM = Vector2.new(-1, 0)
local SWEEP_TO = Vector2.new(1, 0)

type Worn = { tag: BillboardGui, character: Model, sweep: Tween }

local localPlayer = Players.LocalPlayer
local template = ReplicatedStorage:WaitForChild("PartyProps"):WaitForChild("VipTag") :: BillboardGui
local worn: { [Player]: Worn } = {}

local function takeOff(player: Player)
	local tag = worn[player]
	if not tag then
		return
	end
	worn[player] = nil
	tag.sweep:Cancel()
	tag.tag:Destroy()
end

local function putOn(player: Player, character: Model, head: BasePart, humanoid: Humanoid): Worn
	local tag = template:Clone()
	tag.Adornee = head
	tag.StudsOffsetWorldSpace = Vector3.yAxis * (if player == localPlayer then Config.OwnLift else Config.Lift)
	tag.MaxDistance = humanoid.NameDisplayDistance
	tag.Parent = character
	local sweep = tag.Title.Shine.UIGradient
	sweep.Offset = SWEEP_FROM
	local tween = TweenService:Create(
		sweep,
		TweenInfo.new(
			Config.SweepSeconds,
			Enum.EasingStyle.Sine,
			Enum.EasingDirection.InOut,
			-1,
			false,
			Config.SweepGap
		),
		{ Offset = SWEEP_TO }
	)
	tween:Play()
	return { tag = tag, character = character, sweep = tween }
end

local function isShown(player: Player, head: BasePart): boolean
	if head.LocalTransparencyModifier >= 1 then
		return false
	end
	return player ~= localPlayer or not (player:GetAttribute("GameView") or player:GetAttribute("CameraUp"))
end

local function update(player: Player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (player:GetAttribute(ATTRIBUTE) and head and humanoid and character.Parent) then
		takeOff(player)
		return
	end
	if worn[player] and (worn[player].character ~= character or worn[player].tag.Adornee ~= head) then
		takeOff(player)
	end
	worn[player] = worn[player] or putOn(player, character, head, humanoid)
	worn[player].tag.Enabled = isShown(player, head)
end

Players.PlayerRemoving:Connect(takeOff)
while true do
	for _, player in Players:GetPlayers() do
		update(player)
	end
	task.wait(Config.CheckSeconds)
end

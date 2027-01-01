local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Titles")).Tag
local TitleLook = require(script.Parent:WaitForChild("TitleLook"))

local TITLE = "Title"
local TAG_LIFT = "TagLift"

type Worn = { tag: BillboardGui, character: Model, title: string?, near: boolean, stop: (() -> ())? }

local localPlayer = Players.LocalPlayer
local template = ReplicatedStorage:WaitForChild("PartyProps"):WaitForChild("NameTag") :: BillboardGui
local worn: { [Player]: Worn } = {}

local function still(entry: Worn)
	if entry.stop then
		entry.stop()
		entry.stop = nil
	end
end

local function takeOff(player: Player)
	local entry = worn[player]
	if not entry then
		return
	end
	worn[player] = nil
	still(entry)
	entry.tag:Destroy()
end

local function putOn(player: Player, character: Model, head: BasePart, humanoid: Humanoid): Worn
	local tag = template:Clone()
	tag.Adornee = head
	local function lift()
		tag.StudsOffsetWorldSpace = Vector3.yAxis * (Config.Lift + (character:GetAttribute(TAG_LIFT) or 0))
	end
	lift()
	local lifting = character:GetAttributeChangedSignal(TAG_LIFT):Connect(lift)
	tag.Destroying:Once(function()
		lifting:Disconnect()
	end)
	tag.MaxDistance = humanoid.NameDisplayDistance
	tag.Plate.Visible = false
	tag.Player.Text = player.DisplayName
	tag.Player.Visible = player ~= localPlayer
	tag.Parent = character
	return { tag = tag, character = character, title = nil, near = true, stop = nil }
end

local function drawTitle(entry: Worn, title: string?)
	if entry.title == title then
		return
	end
	entry.title = title
	still(entry)
	local plate = entry.tag.Plate
	plate.Visible = title ~= nil
	if title then
		plate.Size = UDim2.fromScale(1, TitleLook.height(title))
		entry.stop = TitleLook.dress(plate, title)
		entry.near = true
	end
end

local function fadeTitle(entry: Worn, near: boolean)
	if entry.near == near or not entry.title then
		return
	end
	entry.near = near
	TitleLook.fade(entry.tag.Plate, entry.title, near)
end

local function isNear(head: BasePart): boolean
	local camera = Workspace.CurrentCamera
	return (camera.CFrame.Position - head.Position).Magnitude <= Config.TitleStuds
end

local function isShown(player: Player, head: BasePart): boolean
	if head.LocalTransparencyModifier >= 1 or localPlayer:GetAttribute("CameraUp") then
		return false
	end
	return player ~= localPlayer or not player:GetAttribute("GameView")
end

local function update(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.DisplayDistanceType ~= Enum.HumanoidDisplayDistanceType.None then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	local head = character and character:FindFirstChild("Head")
	if not (head and humanoid and character.Parent) then
		takeOff(player)
		return
	end
	local entry = worn[player]
	if entry and (entry.character ~= character or entry.tag.Adornee ~= head) then
		takeOff(player)
	end
	entry = worn[player] or putOn(player, character, head, humanoid)
	worn[player] = entry
	drawTitle(entry, player:GetAttribute(TITLE))
	fadeTitle(entry, isNear(head))
	entry.tag.Enabled = isShown(player, head)
end

local function updateAll()
	for _, player in Players:GetPlayers() do
		update(player)
	end
end

Players.PlayerRemoving:Connect(takeOff)
localPlayer:GetAttributeChangedSignal("CameraUp"):Connect(updateAll)
while true do
	updateAll()
	task.wait(Config.CheckSeconds)
end

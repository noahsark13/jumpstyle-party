local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Doors")).Cubicle

local DOOR_TAG = "CubicleDoor"
local OPEN_ATTRIBUTE = "Open"
local TURN_ATTRIBUTE = "Turn"

type Door = {
	leaf: Model,
	blocker: BasePart?,
	closed: CFrame,
	turn: number,
	amount: number,
	target: number,
	connection: RBXScriptConnection,
}

local player = Players.LocalPlayer
local doors: { [Instance]: Door } = {}
local busy: { [Door]: boolean } = {}

local function pose(door: Door)
	local eased = TweenService:GetValue(door.amount, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	door.leaf:PivotTo(door.closed * CFrame.Angles(0, math.rad(Config.OpenDegrees) * door.turn * eased, 0))
end

local function isInTheWay(blocker: BasePart): boolean
	local character = player.Character
	if not character then
		return false
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { character }
	return #Workspace:GetPartsInPart(blocker, params) > 0
end

local function setTarget(door: Door, isOpen: boolean)
	door.target = if isOpen then 1 else 0
	if door.blocker then
		door.blocker.CanCollide = false
	end
	busy[door] = true
end

local function addDoor(instance: Instance)
	if doors[instance] or not instance:IsDescendantOf(Workspace) then
		return
	end
	local leaf = instance:FindFirstChild("Leaf") :: Model
	local isOpen = instance:GetAttribute(OPEN_ATTRIBUTE) == true
	local door: Door
	door = {
		leaf = leaf,
		blocker = leaf:FindFirstChild("Blocker") :: BasePart?,
		closed = leaf:GetPivot(),
		turn = instance:GetAttribute(TURN_ATTRIBUTE),
		amount = if isOpen then 1 else 0,
		target = if isOpen then 1 else 0,
		connection = instance:GetAttributeChangedSignal(OPEN_ATTRIBUTE):Connect(function()
			setTarget(door, instance:GetAttribute(OPEN_ATTRIBUTE) == true)
		end),
	}
	doors[instance] = door
	pose(door)
end

local function removeDoor(instance: Instance)
	local door = doors[instance]
	if not door then
		return
	end
	door.connection:Disconnect()
	door.leaf:PivotTo(door.closed)
	busy[door] = nil
	doors[instance] = nil
end

CollectionService:GetInstanceAddedSignal(DOOR_TAG):Connect(addDoor)
CollectionService:GetInstanceRemovedSignal(DOOR_TAG):Connect(removeDoor)
for _, instance in CollectionService:GetTagged(DOOR_TAG) do
	addDoor(instance)
end

RunService.Heartbeat:Connect(function(dt)
	for door in busy do
		if door.amount ~= door.target then
			local step = dt / Config.SwingSeconds
			door.amount += math.clamp(door.target - door.amount, -step, step)
			pose(door)
		elseif not door.blocker then
			busy[door] = nil
		elseif not isInTheWay(door.blocker) then
			door.blocker.CanCollide = true
			busy[door] = nil
		end
	end
end)

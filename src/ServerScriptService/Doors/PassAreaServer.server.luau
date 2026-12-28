--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.Doors).PassAreas
local Keys = require(ReplicatedStorage.Doors.Keys)

local moving: { [Player]: boolean } = {}

local function isInside(area: BasePart, position: Vector3): boolean
	local offset = area.CFrame:PointToObjectSpace(position)
	local half = area.Size / 2
	return math.abs(offset.X) <= half.X and math.abs(offset.Y) <= half.Y and math.abs(offset.Z) <= half.Z
end

local function areaKeepingOut(player: Player, position: Vector3): BasePart?
	for _, area in CollectionService:GetTagged(Config.Tag) do
		if area:IsA("BasePart") and isInside(area, position) then
			local pass = area:GetAttribute("Pass") :: string
			if not Keys.fits(player, pass) then
				return area
			end
		end
	end
	return nil
end

local function stand(humanoid: Humanoid)
	humanoid.Sit = false
	local giveUpAt = os.clock() + Config.StandSeconds
	while humanoid.SeatPart and os.clock() < giveUpAt do
		task.wait()
	end
	task.wait()
end

local function putOutside(player: Player, character: Model, root: BasePart, area: BasePart)
	moving[player] = true
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.SeatPart then
		stand(humanoid)
	end
	if character.Parent and not (humanoid and humanoid.SeatPart) then
		root.AssemblyLinearVelocity = Vector3.zero
		character:PivotTo((area:FindFirstChild("Outside") :: Attachment).WorldCFrame)
	end
	moving[player] = nil
end

local function check(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") or root.Anchored then
		return
	elseif moving[player] or player:GetAttribute("CarriedBy") then
		return
	end
	local area = areaKeepingOut(player, root.Position)
	if area then
		putOutside(player, character, root, area)
	end
end

while true do
	task.wait(Config.CheckSeconds)
	for _, player in Players:GetPlayers() do
		task.spawn(check, player)
	end
end

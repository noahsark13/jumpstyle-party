--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Carry = require(ServerScriptService.Bar.Carry)
local Landing = require(script.Parent.AdminConfig).Landing

local BODY_HEIGHT = 4
local EYES_UP = 1.5
local LID = Vector3.new(2.4, 0.1, 2.4)
local STEP_UP = 0.5
local FLAT = Vector3.new(1, 0, 1)

local Mover = {}

local lastSpots: { [Player]: CFrame } = {}

local function characters(): { Instance }
	local list = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

local function partsOf(player: Player): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, root, humanoid
end

function Mover.rootOf(player: Player): BasePart?
	local _, root = partsOf(player)
	return root
end

local function floorUnder(position: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = characters()
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(position + Vector3.yAxis * Landing.Above, -Vector3.yAxis * Landing.Drop, params)
	return hit and hit.Position
end

local function isAtFeet(center: Vector3, floor: Vector3): boolean
	local below = center.Y - floor.Y
	return below >= Landing.FeetBelow.least and below <= Landing.FeetBelow.most
end

local function isOpen(from: Vector3, floor: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = characters()
	params.RespectCanCollide = true
	local eyes = from + Vector3.yAxis * EYES_UP
	local way = (floor - from) * FLAT
	local above = floor + Vector3.yAxis * (BODY_HEIGHT + STEP_UP)
	return Workspace:Raycast(eyes, way + way.Unit * LID.X / 2, params) == nil
		and Workspace:Blockcast(CFrame.new(above), LID, -Vector3.yAxis * BODY_HEIGHT, params) == nil
end

local function stand(player: Player, humanoid: Humanoid): boolean
	if not humanoid.SeatPart then
		return true
	end
	humanoid.Sit = false
	local deadline = os.clock() + Landing.StandSeconds
	while humanoid.SeatPart and os.clock() < deadline do
		task.wait()
	end
	task.wait()
	return humanoid.SeatPart == nil and player.Character ~= nil
end

local function put(player: Player, floor: Vector3, look: Vector3): string?
	local character, root, humanoid = partsOf(player)
	if not character or not root or not humanoid then
		return `{player.DisplayName} has no character right now`
	elseif root.Anchored then
		return `{player.DisplayName} is still coming in`
	elseif not stand(player, humanoid) or not root.Parent then
		return `{player.DisplayName} couldn't be moved`
	end
	Carry.drop(player)
	local before = root.CFrame
	local position = floor + Vector3.yAxis * (humanoid.HipHeight + root.Size.Y / 2)
	local toward = (look - position) * FLAT
	local spot = if toward.Magnitude > 0.01
		then CFrame.lookAt(position, position + toward)
		else before.Rotation + position
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(spot)
	lastSpots[player] = before
	return nil
end

function Mover.toPlace(player: Player, place: { at: Vector3, look: Vector3 }, index: number): string?
	local floor = floorUnder(place.at) or place.at
	if index > 1 then
		return Mover.beside(player, floor + Vector3.yAxis * Landing.Above, index)
	end
	return put(player, floor, place.look)
end

function Mover.beside(player: Player, center: Vector3, index: number): string?
	local reach = Landing.RingStart + Landing.RingStep * (index - 1)
	for _, wider in Landing.WiderRings do
		for try = 0, Landing.TurnTries - 1 do
			local angle = math.rad(Landing.RingTurn * (index - 1) + 360 / Landing.TurnTries * try)
			local way = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local floor = floorUnder(center + way * (reach + wider))
			if floor and isAtFeet(center, floor) and isOpen(center, floor) then
				return put(player, floor, center)
			end
		end
	end
	return put(player, floorUnder(center) or center, center)
end

function Mover.back(player: Player): string?
	local spot = lastSpots[player]
	local floor = spot and floorUnder(spot.Position)
	if not spot or not floor then
		return "There's nowhere to go back to yet"
	end
	return put(player, floor, spot.Position + spot.LookVector)
end

function Mover.forget(player: Player)
	lastSpots[player] = nil
end

return Mover

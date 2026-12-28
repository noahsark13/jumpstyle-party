local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Offer = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Doors")).Offer
local Keys = require(ReplicatedStorage:WaitForChild("Doors"):WaitForChild("Keys"))
local SwingDoor = require(script.Parent:WaitForChild("SwingDoor"))

local FLAT = Vector3.new(1, 0, 1)

local player = Players.LocalPlayer

local PassDoor = {}

local function walker(): (BasePart?, Vector3)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.SeatPart or player:GetAttribute("CarriedBy") then
		return nil, Vector3.zero
	end
	return root, humanoid.MoveDirection
end

local function offerAt(blocker: BasePart, passId: number)
	local isArmed = true
	RunService.Heartbeat:Connect(function()
		if not blocker.CanCollide then
			return
		end
		local root, heading = walker()
		if not root then
			return
		end
		local offset = blocker.CFrame:PointToObjectSpace(root.Position)
		if
			math.abs(offset.Z) > Offer.RearmDistance
			or math.abs(offset.X) > blocker.Size.X / 2 + Offer.RearmDistance
		then
			isArmed = true
			return
		end
		local isAtDoor = math.abs(offset.Z) <= Offer.Reach
			and math.abs(offset.X) <= blocker.Size.X / 2
			and math.abs(offset.Y) <= blocker.Size.Y / 2
		local inward = blocker.CFrame:VectorToWorldSpace(Vector3.new(0, 0, -math.sign(offset.Z))) * FLAT
		if isArmed and isAtDoor and heading:Dot(inward) >= Offer.LeastHeading then
			isArmed = false
			MarketplaceService:PromptGamePassPurchase(player, passId)
		end
	end)
end

function PassDoor.bind(door: Instance, swing: SwingDoor.Swing, pass: string, passId: number?)
	local blocker = door:WaitForChild("Blocker") :: BasePart
	local walls = door:WaitForChild("Walls")

	local function mayEnter(other: Player): boolean
		return Keys.fits(other, pass)
	end

	local function update()
		local isLocked = not mayEnter(player)
		blocker.CanCollide = isLocked
		for _, wall in walls:GetChildren() do
			wall.CanCollide = isLocked
		end
	end

	SwingDoor.bind(door, swing, mayEnter)
	walls.ChildAdded:Connect(update)
	Keys.changed(player, pass, update)
	update()
	if passId then
		offerAt(blocker, passId)
	end
end

return PassDoor

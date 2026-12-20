local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.Seating)

local SEAT_WELD = "SeatWeld"

local seats = Workspace:WaitForChild("Club"):WaitForChild("Seats")

local function hipsBelowRoot(root: BasePart): number?
	local character = root.Parent
	local lowerTorso = character and character:FindFirstChild("LowerTorso")
	if lowerTorso and lowerTorso:IsA("BasePart") then
		local rootAttachment = root:FindFirstChild("RootRigAttachment")
		local torsoAttachment = lowerTorso:FindFirstChild("RootRigAttachment")
		if not (rootAttachment and torsoAttachment) then
			return nil
		end
		return torsoAttachment.Position.Y - rootAttachment.Position.Y + lowerTorso.Size.Y / 2
	end
	local torso = character and character:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso.Size.Y / 2
	end
	return nil
end

local function lowerOntoCushion(weld: Instance)
	if weld.Name ~= SEAT_WELD or not weld:IsA("Weld") then
		return
	end
	local root = weld.Part1
	local below = root and hipsBelowRoot(root)
	if not below then
		return
	end
	local height = (weld.C0 * weld.C1:Inverse()).Y
	weld.C0 = CFrame.new(0, below + Config.HipsAboveCushion - height, 0) * weld.C0
end

local function watch(seat: Instance)
	if not seat:IsA("Seat") then
		return
	end
	seat.ChildAdded:Connect(lowerOntoCushion)
	local weld = seat:FindFirstChild(SEAT_WELD)
	if weld then
		lowerOntoCushion(weld)
	end
end

seats.ChildAdded:Connect(watch)
for _, seat in seats:GetChildren() do
	watch(seat)
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Doors"))
local PassDoor = require(script.Parent:WaitForChild("PassDoor"))
local SwingDoor = require(script.Parent:WaitForChild("SwingDoor"))

if not Config.HasOffices then
	return
end

local office = Workspace:WaitForChild("Club"):WaitForChild("Entry"):WaitForChild("Office")
PassDoor.bind(office:WaitForChild("StaffDoor"), Config.Office, "Staff")
PassDoor.bind(office:WaitForChild("OfficeDoor"), Config.Office, "Office")

local sideDoors = office:WaitForChild("SideDoors")
local function bindSide(door: Instance)
	SwingDoor.bind(door, Config.SideOffice)
end
sideDoors.ChildAdded:Connect(bindSide)
for _, door in sideDoors:GetChildren() do
	task.spawn(bindSide, door)
end

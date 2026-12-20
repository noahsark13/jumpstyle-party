local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Doors"))
local SwingDoor = require(script.Parent:WaitForChild("SwingDoor"))

local door = Workspace:WaitForChild("Club"):WaitForChild("VipRedLounge"):WaitForChild("Door")
SwingDoor.bind(door, Config.RedLounge)

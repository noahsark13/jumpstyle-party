local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Doors"))
local VipDoor = require(script.Parent:WaitForChild("VipDoor"))

local door = Workspace:WaitForChild("Club"):WaitForChild("VipRedLounge"):WaitForChild("Door")
VipDoor.bind(door, Config.RedLounge)

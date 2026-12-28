local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Doors"))
local PassDoor = require(script.Parent:WaitForChild("PassDoor"))
local Passes = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Passes"))

local door = Workspace:WaitForChild("Club"):WaitForChild("Entry"):WaitForChild("BackstageDoor")
PassDoor.bind(door, Config.Backstage, "Backstage", Passes.Vip.PassId)
